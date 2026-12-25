import { useRef, useState } from 'react'
import {
  Files,
  ArrowRight,
  FileText,
  ShoppingBag,
  Search,
  ChevronRight,
  Clock3,
  CheckCircle2,
  XCircle,
  Inbox,
} from 'lucide-react'
import {
  Go,
  Role,
  Supplier,
  Doc,
  Summary,
  ReportRow,
  label,
  money,
  day,
  title,
  isInvoice,
  form,
  statuses,
  api,
  useTask,
  useData,
  Notice,
  Wait,
  Badge,
  Modal,
  Heading,
} from './shared'

function Table({ docs, go }: { docs: Doc[]; go: Go }) {
  if (!docs.length)
    return (
      <div className="empty">
        <Inbox />
        <h3>No documents here</h3>
        <p>New documents will appear here when they match this view.</p>
      </div>
    )
  return (
    <div className="scroll">
      <table>
        <thead>
          <tr>
            {['Document', 'Supplier', 'Uploaded', 'Total', 'Status', ''].map((h) => (
              <th key={h}>{h}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {docs.map((d) => (
            <tr key={d.document_id} onClick={() => go('document/' + d.document_id)}>
              <td>
                <button className="cell">
                  <span className={isInvoice(d) ? 'tile' : 'tile order'}>
                    {isInvoice(d) ? <FileText /> : <ShoppingBag />}
                  </span>
                  <span>
                    <strong>{title(d)}</strong>
                    <small>{label(d.doc_type)}</small>
                  </span>
                </button>
              </td>
              <td>{d.supplier}</td>
              <td>{day(d.uploaded_at)}</td>
              <td className="number">{money(d.total_amount, d.currency)}</td>
              <td>
                <Badge state={d.status} />
              </td>
              <td>
                <ChevronRight size={15} />
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}
export function Documents({ role, go, version }: { role: Role; go: Go; version: number }) {
  const [query, search] = useState(''),
    [status, filter] = useState(role === 'REVIEWER' ? 'IN_REVIEW' : '')
  const { data, error } = useData<Doc[]>('documents', version)
  if (!data) return <Wait error={error} />
  const docs = data.filter(
    (d) =>
      (!status || d.status === status) &&
      [d.supplier, d.file_name, d.reference, d.doc_type.replace('_', ' ')]
        .join(' ')
        .toLowerCase()
        .includes(query.toLowerCase()),
  )
  return (
    <>
      <Heading
        title="Documents"
        subtitle={
          role === 'UPLOADER'
            ? 'Manage your uploads and track decisions.'
            : 'Browse invoices and purchase orders.'
        }
      />
      <section className="panel">
        <div className="row pad">
          <div className="search">
            <Search />
            <input
              placeholder="Search documents or suppliers"
              value={query}
              onChange={(e) => search(e.target.value)}
            />
          </div>
          <select aria-label="Filter by status" value={status} onChange={(e) => filter(e.target.value)}>
            <option value="">All statuses ({data.length})</option>
            {statuses.map((s) => (
              <option key={s} value={s}>
                {label(s)} ({data.filter((d) => d.status === s).length})
              </option>
            ))}
          </select>
        </div>
        <Table docs={docs} go={go} />
      </section>
    </>
  )
}
const reports = {
  activity: ['Upload activity', 'Document status by uploader and type.'],
  spending: [
    'Approved supplier totals',
    'Approved invoices and orders are shown separately in each currency.',
  ],
  issues: ['Open validation issues', 'Unresolved findings on drafts and documents in review.'],
  extraction: [
    'Extraction performance',
    'Each retry counts as an attempt. Confidence excludes unscored attempts.',
  ],
  duplicates: [
    'Duplicate reviews',
    'Filters apply to suspected copies. Each comparison has its own review status.',
  ],
  matching: [
    'Order matching',
    'Approved and in-review documents. Confirmed links take priority over pending matches.',
  ],
  decisions: [
    'Reviewer decisions',
    'Average hours run from upload to final decision, including time in draft.',
  ],
}

type ReportName = keyof typeof reports
type Group = { name: string; ids: number[] }

function cellValue(row: ReportRow, key: string) {
  const value = row[key]
  if (value == null) return '—'
  if (key === 'average_value' || key === 'approved_total') return money(String(value), '')
  if (['doc_type', 'severity', 'flag_status', 'rule_code'].includes(key)) return label(String(value))
  return String(value)
}

function ReportTable({ rows, inspect }: { rows: ReportRow[]; inspect: (group: Group) => void }) {
  if (!rows.length) return <p className="pad muted">0 results for these filters.</p>
  const columns = Object.keys(rows[0]).filter((key) => key !== 'document_ids')
  return (
    <div className="scroll">
      <table aria-label="Report results">
        <thead>
          <tr>
            {columns.map((key) => (
              <th key={key}>{label(key)}</th>
            ))}
            <th>Documents in group</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((row, index) => {
            const name = columns
              .filter((key) =>
                [
                  'uploader',
                  'doc_type',
                  'supplier',
                  'currency',
                  'severity',
                  'rule_code',
                  'engine',
                  'flag_status',
                  'reviewer',
                ].includes(key),
              )
              .map((key) => cellValue(row, key))
              .join(' · ')
            return (
              <tr key={index}>
                {columns.map((key) => (
                  <td className="number" key={key}>
                    {cellValue(row, key)}
                  </td>
                ))}
                <td>
                  <button
                    className="link"
                    aria-label={'View documents for ' + name}
                    onClick={() => inspect({ name, ids: row.document_ids })}
                  >
                    View {row.document_ids.length} <ArrowRight />
                  </button>
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

export function Dashboard({ vendors, version, go }: { vendors: Supplier[]; version: number; go: Go }) {
  const [filters, setFilters] = useState(''),
    [selected, select] = useState<string | Group>(''),
    [report, setReport] = useState<ReportName>('activity')
  const detail = useRef<HTMLElement>(null)
  const { data, error } = useData<Summary>('dashboard?report=' + report + '&' + filters, version)
  const visible =
    data?.documents.filter((doc) =>
      typeof selected === 'string'
        ? !selected || doc.status === selected
        : selected.ids.includes(doc.document_id),
    ) || []
  function inspect(group: Group | string) {
    select(group)
    detail.current?.scrollIntoView({ block: 'start' })
  }
  const count = (s: string) => data?.summary.find((r) => r.status === s)?.count || 0
  const cards = [
    { name: 'All documents', n: data?.documents.length, icon: Files, s: '' },
    { name: 'In review', n: count('IN_REVIEW'), icon: Clock3, s: 'IN_REVIEW' },
    { name: 'Approved', n: count('APPROVED'), icon: CheckCircle2, s: 'APPROVED' },
    { name: 'Rejected', n: count('REJECTED'), icon: XCircle, s: 'REJECTED' },
  ]
  return (
    <>
      <Heading
        title="Dashboard"
        subtitle="Reports use the upload date in Cairo. Both dates are included."
      >
        <label className="report-picker">
          Report
          <select
            value={report}
            onChange={(e) => {
              setReport(e.target.value as ReportName)
              select('')
            }}
          >
            {Object.entries(reports).map(([key, [name]]) => (
              <option value={key} key={key}>
                {name}
              </option>
            ))}
          </select>
        </label>
      </Heading>
      <form
        className="filters"
        onSubmit={(e) => {
          const fields = form(e)
          setFilters(new URLSearchParams(Object.entries(fields).filter(([, v]) => v)).toString())
          select('')
        }}
        onReset={() => {
          setFilters('')
          select('')
        }}
      >
        <label>
          From
          <input type="date" name="start" />
        </label>
        <label>
          To
          <input name="end" type="date" />
        </label>
        <label>
          Supplier
          <select name="supplier">
            <option value="">All suppliers</option>
            {vendors.map((v) => (
              <option key={v.supplier_id} value={v.supplier_id}>
                {v.name}
              </option>
            ))}
          </select>
        </label>
        <label>
          Document type
          <select name="kind">
            <option value="">All types</option>
            <option value="INVOICE">Invoice</option>
            <option value="PURCHASE_ORDER">Purchase order</option>
          </select>
        </label>
        <button className="primary">Apply</button>
        <button type="reset">Reset</button>
      </form>
      {!data ? (
        <Wait error={error} />
      ) : (
        <>
          <div className="cards">
            {cards.map((c) => (
              <button
                key={c.name}
                className={'metric ' + (selected === c.s ? 'chosen' : '')}
                onClick={() => inspect(c.s)}
              >
                <span className={'tile ' + c.s}>
                  <c.icon />
                </span>
                <span>
                  {c.name}
                  <strong>{c.n}</strong>
                </span>
              </button>
            ))}
          </div>
          <div className="reports">
            <section className="panel pad">
              <div className="row">
                <h3>Review progress</h3>
                <small>{count('DRAFT')} drafts</small>
              </div>
              <div className="bar">
                {statuses.map((s) => (
                  <i key={s} className={s} style={{ flexGrow: count(s) }} />
                ))}
              </div>
              <div className="legend">
                {statuses.map((s) => (
                  <button key={s} onClick={() => inspect(s)}>
                    <i className={s} />
                    {label(s)} · {count(s)}
                  </button>
                ))}
              </div>
              <p className="muted">{data.issues} unresolved findings on open documents</p>
            </section>
            <section className="panel pad">
              <h3>Approved value</h3>
              {data.totals.length ? (
                data.totals.map((x) => (
                  <div className="row total" key={x.doc_type + x.currency}>
                    <span>{label(x.doc_type)}</span>
                    <strong>{money(x.amount, x.currency)}</strong>
                  </div>
                ))
              ) : (
                <p className="muted">No approved amounts in this view.</p>
              )}
            </section>
          </div>
          <section className="panel report-results">
            <div className="pad">
              <h2>{reports[report][0]}</h2>
              <p className="muted">{reports[report][1]}</p>
            </div>
            <ReportTable rows={data.report} inspect={inspect} />
          </section>
          <section className="panel" ref={detail}>
            <div className="row pad">
              <h2>
                {typeof selected === 'string' ? label(selected) || 'All documents' : selected.name} ·{' '}
                {visible.length}
              </h2>
              {selected && (
                <button className="link" onClick={() => select('')}>
                  Show all
                </button>
              )}
            </div>
            <Table docs={visible} go={go} />
          </section>
        </>
      )}
    </>
  )
}
export function Upload({ vendors, close, go }: { vendors: Supplier[]; close: () => void; go: Go }) {
  const task = useTask()
  return (
    <Modal title="Upload document" close={close}>
      {!vendors.length ? (
        <p>Ask your administrator to link a supplier first.</p>
      ) : (
        <form
          onSubmit={(e) => {
            e.preventDefault()
            const body = new FormData(e.currentTarget)
            task.run(async () => {
              const doc = await api<{ document_id: number }>('documents', 'POST', body)
              close()
              go('document/' + doc.document_id)
            })
          }}
        >
          <label>
            Document type
            <select name="kind">
              <option value="INVOICE">Invoice</option>
              <option value="PURCHASE_ORDER">Purchase order</option>
            </select>
          </label>
          <label>
            Supplier
            <select required name="supplier">
              <option value="">Choose a supplier</option>
              {vendors.map((v) => (
                <option key={v.supplier_id} value={v.supplier_id}>
                  {v.name}
                </option>
              ))}
            </select>
          </label>
          <label>
            Source document
            <input type="file" required name="file" accept=".pdf,.jpg,.jpeg,.png" />
            <small>PDF up to 10 pages, JPG or PNG · 10 MB maximum</small>
          </label>
          <Notice error={task.error} />
          <button disabled={task.busy} className="primary wide">
            {task.busy ? 'Uploading…' : 'Create draft'}
            <ArrowRight />
          </button>
        </form>
      )}
    </Modal>
  )
}

import { useState } from 'react'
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
export function Dashboard({ vendors, version, go }: { vendors: Supplier[]; version: number; go: Go }) {
  const [filters, setFilters] = useState(''),
    [selected, select] = useState('')
  const { data, error } = useData<Summary>('dashboard?' + filters, version)
  const count = (s: string) => data?.summary.find((r) => r.status === s)?.count || 0
  const cards = [
    { name: 'All documents', n: data?.documents.length, icon: Files, s: '' },
    { name: 'In review', n: count('IN_REVIEW'), icon: Clock3, s: 'IN_REVIEW' },
    { name: 'Approved', n: count('APPROVED'), icon: CheckCircle2, s: 'APPROVED' },
    { name: 'Rejected', n: count('REJECTED'), icon: XCircle, s: 'REJECTED' },
  ]
  return (
    <>
      <Heading title="Dashboard" subtitle="Document activity and approval totals for your company." />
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
                onClick={() => select(c.s)}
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
                  <button key={s} onClick={() => select(s)}>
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
          <section className="panel">
            <div className="row pad">
              <h2>{selected ? label(selected) : 'All documents'}</h2>
              {selected && (
                <button className="link" onClick={() => select('')}>
                  Show all
                </button>
              )}
            </div>
            <Table docs={data.documents.filter((d) => !selected || d.status === selected)} go={go} />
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

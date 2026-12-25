import { useState } from 'react'
import {
  ArrowRight,
  Plus,
  Check,
  ArrowLeft,
  X,
  ScanLine,
  ExternalLink,
  ArrowUpRight,
} from 'lucide-react'
import {
  Go,
  User,
  Supplier,
  Line,
  Pair,
  Extraction,
  Detail,
  FormMap,
  label,
  money,
  day,
  title,
  isInvoice,
  api,
  useTask,
  useData,
  Notice,
  Wait,
  Badge,
  Heading,
} from './shared'

export function RecordPage({
  did,
  user,
  vendors,
  go,
}: {
  did: number
  user: User
  vendors: Supplier[]
  go: Go
}) {
  const [v, update] = useState(0),
    [message, msg] = useState('')
  const { data: d, error } = useData<Detail>('documents/' + did, v)
  const url = '/api/documents/' + did + '/file'
  const refresh = (s: string) => {
    msg(s)
    update(v + 1)
  }
  if (!d)
    return (
      <>
        <button onClick={() => go('Documents')}>
          <ArrowLeft />
          Documents
        </button>
        <Wait error={error} />
      </>
    )
  const editing = user.role === 'UPLOADER' && d.status === 'DRAFT'
  const reviewing =
    user.role === 'REVIEWER' && d.status === 'IN_REVIEW' && d.uploaded_by !== user.employee_id
  return (
    <>
      <button className="link" onClick={() => go('Documents')}>
        <ArrowLeft />
        Documents
      </button>
      <Heading
        title={title(d)}
        subtitle={label(d.doc_type) + ' · ' + d.uploader + ' · ' + day(d.uploaded_at)}
      >
        <Badge state={d.status} />
      </Heading>
      {message && (
        <p className="success" role="status">
          {message}
        </p>
      )}
      <div className="split">
        <section className="panel preview">
          <div className="row pad">
            <h3>Source file</h3>
            {d.available && (
              <a href={url} target="_blank" rel="noreferrer">
                Open file <ExternalLink size={16} />
              </a>
            )}
          </div>
          {!d.available ? (
            <p className="pad muted">No source file stored for this record.</p>
          ) : d.file_type === 'application/pdf' ? (
            <iframe title={d.file_name} src={url} />
          ) : (
            <img src={url} alt={d.file_name} />
          )}
        </section>
        <div className="stack">
          {editing ? <Editor d={d} vendors={vendors} refresh={refresh} /> : <ReadOnly d={d} />}
          {!editing && <Review d={d} active={reviewing} refresh={refresh} />}
          {d.decision && (
            <section className="panel pad">
              <h3>
                {label(d.decision.decision)} by {d.decision.full_name}
              </h3>
              <p>{d.decision.comments}</p>
              <small>{new Date(d.decision.decided_at).toLocaleString()}</small>
            </section>
          )}
          {!editing && <History entries={d.extractions} />}
        </div>
      </div>
    </>
  )
}
function History({ entries }: { entries: Extraction[] }) {
  return (
    <section className="panel pad">
      <h3>Extraction history · {entries.length}</h3>
      {!entries.length && <p className="muted">No attempts yet.</p>}
      {entries.map((x) => (
        <details key={x.result_id}>
          <summary>
            {x.engine} · {new Date(x.extracted_at).toLocaleString()}{' '}
            {x.confidence_score != null && ' · ' + x.confidence_score + '%'}
          </summary>
          <pre>{x.raw_text || 'No text returned.'}</pre>
        </details>
      ))}
    </section>
  )
}
// Use integer thousandths and ten-thousandths so a half cent rounds as it does in PostgreSQL.
function lineSubtotal(lines: Line[]) {
  function scaled(value: number | string, places: number) {
    if (!/^\d{1,15}(\.\d{1,4})?$/.test(String(value))) return 0n
    const [whole, decimals = ''] = String(value).split('.')
    return BigInt(whole + decimals.padEnd(places, '0').slice(0, places))
  }
  const cents = lines.reduce((sum, line) => {
    const product = scaled(line.quantity, 3) * scaled(line.unit_price, 4)
    return sum + (product + 50000n) / 100000n
  }, 0n)
  return String(cents / 100n) + '.' + String(cents % 100n).padStart(2, '0')
}

function Editor({
  d,
  vendors,
  refresh,
}: {
  d: Detail
  vendors: Supplier[]
  refresh: (s: string) => void
}) {
  const task = useTask(),
    invoice = isInvoice(d)
  const [fields, set] = useState<FormMap>({
    supplier_id: String(d.supplier_id),
    supplier_tax: d.supplier_tax || '',
    reference: d.reference || '',
    currency: d.currency || '',
    issued: d.issued || '',
    deadline: d.deadline || '',
    total_amount: String(d.total_amount ?? ''),
    subtotal: String(d.subtotal ?? ''),
    tax_amount: String(d.tax_amount ?? ''),
  })
  const [lines, update] = useState<Line[]>(d.lines),
    [entries, history] = useState(d.extractions),
    [note, message] = useState('')
  const setField = (key: string, value: string) => set({ ...fields, [key]: value })
  function input(k: string, name: string, type = 'text') {
    return (
      <label>
        {name}
        <input
          type={type}
          step={type === 'number' ? '0.01' : undefined}
          min={type === 'number' ? '0' : undefined}
          maxLength={k === 'currency' ? 3 : 80}
          value={fields[k]}
          onChange={(e) => setField(k, k === 'currency' ? e.target.value.toUpperCase() : e.target.value)}
        />
      </label>
    )
  }
  function extract() {
    task.run(async () => {
      const result = await api<{ fields: FormMap & { lines?: Line[] }; warning?: string }>(
        'documents/' + d.document_id + '/extract',
        'POST',
      )
      const { lines: items, ...suggested } = result.fields
      set((prev) => ({
        ...prev,
        ...Object.fromEntries(Object.entries(suggested).filter(([k]) => !prev[k])),
      }))
      if (items) update((current) => (current.length ? current : items))
      history((await api<Detail>('documents/' + d.document_id)).extractions)
      message(
        result.warning ||
          'Check the extracted values and supplier against the source. Existing fields were preserved.',
      )
    })
  }
  function save(submit: boolean) {
    task.run(async () => {
      const clean = Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, v === '' ? null : v]))
      await api('documents/' + d.document_id, 'PUT', { ...clean, submit, lines })
      refresh(submit ? 'Submitted for review.' : 'Draft saved.')
    })
  }
  const amount = lineSubtotal(lines)
  const linkedTax = vendors.find((v) => v.supplier_id === Number(fields.supplier_id))?.tax_number
  const mismatch = Boolean(fields.supplier_tax.trim() && linkedTax !== fields.supplier_tax.trim())
  return (
    <>
      <section className="panel pad">
        <div className="row">
          <h2>Document details</h2>
          <button disabled={task.busy || !d.available} onClick={extract}>
            <ScanLine />
            {entries.length ? 'Retry extraction' : 'Extract data'}
          </button>
        </div>
        {note && <p className="success">{note}</p>}
        <label>
          Supplier
          <select value={fields.supplier_id} onChange={(e) => setField('supplier_id', e.target.value)}>
            {vendors.map((v) => (
              <option key={v.supplier_id} value={v.supplier_id}>
                {v.name}
              </option>
            ))}
          </select>
        </label>
        {(fields.supplier_tax || d.supplier_tax || entries.length > 0) && (
          <>
            {input('supplier_tax', 'Tax number on source')}
            {mismatch && (
              <p className="error">
                The selected supplier uses {linkedTax}. Check the source and correct the number or select
                the matching supplier.
              </p>
            )}
          </>
        )}
        <div className="grid">
          {input('reference', invoice ? 'Invoice number' : 'Order number')}
          {input('currency', 'Currency')}
          {input('issued', invoice ? 'Invoice date' : 'Order date', 'date')}
          {input('deadline', invoice ? 'Due date' : 'Delivery date', 'date')}
        </div>
        <div className="row">
          <h3>Line items</h3>
          <button onClick={() => update([...lines, { description: '', quantity: '1', unit_price: '' }])}>
            <Plus />
            Add line
          </button>
        </div>
        {lines.length > 0 && (
          <div className="line">
            <small>Description</small>
            <small>Qty</small>
            <small>Unit price</small>
          </div>
        )}
        {lines.map((l, i) => (
          <div key={i} className="line">
            {(['description', 'quantity', 'unit_price'] as const).map((k) => (
              <input
                aria-label={k + ' ' + (i + 1)}
                key={k}
                value={l[k]}
                type={k === 'description' ? 'text' : 'number'}
                min="0"
                step="any"
                onChange={(e) =>
                  update(lines.map((r, n) => (n === i ? { ...r, [k]: e.target.value } : r)))
                }
              />
            ))}
            <button
              title="Remove line"
              aria-label={'Remove line ' + (i + 1)}
              className="icon"
              onClick={() => update(lines.filter((_, n) => n !== i))}
            >
              <X />
            </button>
          </div>
        ))}
        <p className="muted">Calculated line subtotal · {money(amount, fields.currency)}</p>
        <div className="grid">
          {invoice && input('subtotal', 'Printed subtotal', 'number')}
          {invoice && input('tax_amount', 'Tax', 'number')}
          {input('total_amount', 'Printed total', 'number')}
        </div>
        <Notice error={task.error} />
        <div className="actions">
          <button disabled={task.busy} onClick={() => save(false)}>
            Save draft
          </button>
          <button disabled={task.busy || mismatch} className="primary" onClick={() => save(true)}>
            Submit for review
            <ArrowRight />
          </button>
        </div>
      </section>
      <History entries={entries} />
    </>
  )
}
function ReadOnly({ d }: { d: Detail }) {
  return (
    <section className="panel pad">
      <h2>{d.supplier}</h2>
      <small>Tax number {d.tax_number}</small>
      <p className="muted">
        Issued {d.issued || '—'} · {isInvoice(d) ? 'Due' : 'Delivery'} {d.deadline || '—'}
      </p>
      {d.lines.map((l, i) => (
        <div key={i} className="row total">
          <span>{l.description}</span>
          <strong>
            {l.quantity} × {money(String(l.unit_price), d.currency)}
          </strong>
        </div>
      ))}
      <div className="row total">
        Calculated line subtotal<strong>{money(lineSubtotal(d.lines), d.currency)}</strong>
      </div>
      {isInvoice(d) && (
        <>
          <div className="row total">
            Printed subtotal<strong>{money(d.subtotal, d.currency)}</strong>
          </div>
          <div className="row total">
            Tax<strong>{money(d.tax_amount, d.currency)}</strong>
          </div>
        </>
      )}
      <div className="row total">
        <h3>Printed total</h3>
        <h3>{money(d.total_amount, d.currency)}</h3>
      </div>
    </section>
  )
}
function Review({ d, active, refresh }: { d: Detail; active: boolean; refresh: (s: string) => void }) {
  const task = useTask(),
    [comments, note] = useState('')
  const blocked =
    d.issues.some((i) => !i.is_resolved && i.severity === 'BLOCKING') ||
    d.flags?.some((x) => x.status !== 'DISMISSED')
  const send = (action: string, outcome: string, target?: number) =>
    task.run(async () => {
      await api('documents/' + d.document_id + '/review', 'POST', { action, target, outcome, comments })
      refresh('Review saved.')
    })
  function pairs(items: Pair[] | undefined, type: string) {
    return items?.map((p) => (
      <div className="finding" key={type + p.other_id}>
        <div className="row">
          <a href={'#document/' + p.other_id} target="_blank" rel="noreferrer">
            {type === 'flag' ? 'Possible duplicate' : 'Order match'} · #{p.other_id}{' '}
            <ArrowUpRight size={16} />
          </a>
          <Badge state={p.status} />
        </div>
        <p>Score {p.score} / 100</p>
        {active && p.status === 'PENDING' && (
          <div className="actions">
            <button disabled={task.busy} onClick={() => send(type, 'CONFIRMED', p.other_id)}>
              Confirm
            </button>
            <button disabled={task.busy} onClick={() => send(type, 'DISMISSED', p.other_id)}>
              Dismiss
            </button>
          </div>
        )}
      </div>
    ))
  }
  return (
    <>
      <section className="panel pad">
        <h2>Review checks</h2>
        {!d.issues.length && !d.flags?.length && !d.matches?.length && (
          <p className="muted">No findings to display.</p>
        )}
        {d.issues.map((i) => (
          <div className="finding" key={i.issue_id}>
            <Badge state={i.is_resolved ? 'RESOLVED' : i.severity} />
            <p>{i.message}</p>
            {active && !i.is_resolved && (
              <button disabled={task.busy} onClick={() => send('issue', 'RESOLVED', i.issue_id)}>
                Mark resolved
              </button>
            )}
          </div>
        ))}
        {pairs(d.flags, 'flag')}
        {pairs(d.matches, 'match')}
        <Notice error={task.error} />
      </section>
      {active && (
        <section className="panel pad">
          <h2>Final decision</h2>
          <label>
            Comments (optional)
            <textarea value={comments} onChange={(e) => note(e.target.value)} />
          </label>
          {blocked && (
            <p className="muted">
              Resolve blocking findings and dismiss false duplicates before approval. Reject confirmed
              duplicates.
            </p>
          )}
          <div className="actions">
            {['REJECTED', 'APPROVED'].map((s) => (
              <button
                key={s}
                disabled={task.busy || (s === 'APPROVED' && blocked)}
                className={s === 'APPROVED' ? 'primary' : 'danger'}
                onClick={() => {
                  if (confirm('Record a final decision of ' + label(s) + '?')) send('decision', s)
                }}
              >
                {s === 'APPROVED' ? (
                  <>
                    <Check />
                    Approve
                  </>
                ) : (
                  <>
                    <X />
                    Reject
                  </>
                )}
              </button>
            ))}
          </div>
        </section>
      )}
    </>
  )
}

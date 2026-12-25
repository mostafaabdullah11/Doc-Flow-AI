import { useState, useEffect, type ReactNode, type FormEvent } from 'react'
import { Layers, X, AlertCircle } from 'lucide-react'

export type Go = (path: string) => void
export type Role = 'ADMIN' | 'UPLOADER' | 'REVIEWER'
export type User = { employee_id: number; full_name: string; company: string; role: Role; email: string }
export type Supplier = {
  supplier_id: number
  name: string
  tax_number: string
  shared: boolean
  email: string
  phone: string
  city: string
  country: string
  street: string
}
export type Line = { description: string; quantity: string | number; unit_price: string | number }
export type Issue = { issue_id: number; message: string; severity: string; is_resolved: boolean }
export type Pair = { other_id: number; score: number; status: string }
export type Extraction = {
  result_id: number
  engine: string
  confidence_score: number | null
  raw_text: string
  extracted_at: string
}
export type Doc = {
  document_id: number
  file_name: string
  file_type: string
  doc_type: string
  status: string
  uploaded_at: string
  uploaded_by: number
  uploader: string
  reference: string
  supplier_id: number
  supplier: string
  total_amount: string | null
  currency: string
  issued: string
  deadline: string
  subtotal: string | null
  tax_amount: string | null
  tax_number: string
}
export type Detail = Doc & {
  supplier_tax: string | null
  lines: Line[]
  available: boolean
  issues: Issue[]
  matches?: Pair[]
  flags?: Pair[]
  extractions: Extraction[]
  decision?: { full_name: string; decision: string; comments: string; decided_at: string }
}
export type ReportRow = {
  document_ids: number[]
  [key: string]: string | number | number[] | null
}
export type Summary = {
  report: ReportRow[]
  documents: Doc[]
  issues: number
  summary: { status: string; count: number }[]
  totals: { currency: string; doc_type: string; amount: string }[]
}
export type FormMap = Record<string, string>
export const label = (s: string) =>
  s
    ?.toLowerCase()
    .replaceAll('_', ' ')
    .replace(/^./, (c) => c.toUpperCase())
export function money(n: string | null, c: string) {
  if (n == null) return '—'
  const [whole, fraction = ''] = n.split('.')
  const decimals = fraction.replace(/0+$/, '').padEnd(2, '0')
  return (c || '') + ' ' + BigInt(whole).toLocaleString('en-US') + '.' + decimals
}
export const day = (s: string) =>
  new Date(s).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' })
export const title = (d: Doc) => d.reference || d.file_name
export const isInvoice = (d: Doc) => d.doc_type === 'INVOICE'
export const form = (e: FormEvent<HTMLFormElement>) => {
  e.preventDefault()
  return Object.fromEntries(new FormData(e.currentTarget)) as FormMap
}
export const statuses = ['DRAFT', 'IN_REVIEW', 'APPROVED', 'REJECTED']

export async function api<T = void>(path: string, method = 'GET', body?: unknown): Promise<T> {
  const isFile = body instanceof FormData
  const response = await fetch('/api/' + path, {
    method,
    headers: { 'X-DocFlow': '1', ...(!isFile && body ? { 'Content-Type': 'application/json' } : {}) },
    body: isFile ? body : JSON.stringify(body),
  })
  const result = await response.json().catch(() => null)
  if (!response.ok) {
    if (response.status === 401 && path !== 'login') window.dispatchEvent(new Event('expired'))
    throw new Error(result?.detail || 'Could not complete this request. Please retry.')
  }
  return result
}
export function useTask() {
  const [error, setError] = useState(''),
    [busy, setBusy] = useState(false)
  async function run(fn: () => Promise<void>) {
    if (busy) return
    setError('')
    setBusy(true)
    try {
      await fn()
    } catch (e) {
      setError((e as Error).message)
    } finally {
      setBusy(false)
    }
  }
  return { run, busy, error, clear: () => setError('') }
}
export function useData<T>(path: string, version = 0) {
  const [state, set] = useState<{ data?: T; error?: string }>({})
  useEffect(() => {
    let live = true
    set({})
    api<T>(path)
      .then((data) => {
        if (live) set({ data })
      })
      .catch((e) => {
        if (live) set({ error: e.message })
      })
    return () => {
      live = false
    }
  }, [path, version])
  return state
}
export function Notice({ error }: { error?: string }) {
  return error ? (
    <p className="error" role="alert">
      <AlertCircle size={18} />
      {error}
    </p>
  ) : null
}
export function Wait({ error }: { error?: string }) {
  return error ? <Notice error={error} /> : <p className="muted">Loading…</p>
}
export function Brand() {
  return (
    <div className="brand">
      <span>
        <Layers size={23} strokeWidth={2.4} />
      </span>
      DocFlow <b>AI</b>
    </div>
  )
}
export function Badge({ state }: { state: string }) {
  return <span className={'badge ' + state}>{label(state)}</span>
}
export function Modal({
  title,
  close,
  children,
}: {
  title: string
  close: () => void
  children: ReactNode
}) {
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (e.key === 'Escape') close()
    }
    document.addEventListener('keydown', key)
    return () => document.removeEventListener('keydown', key)
  }, [close])
  return (
    <div className="veil">
      <section role="dialog" aria-modal="true" aria-label={title} className="sheet">
        <div className="row">
          <h2>{title}</h2>
          <button className="icon" onClick={close} aria-label="Close">
            <X />
          </button>
        </div>
        {children}
      </section>
    </div>
  )
}
export function Heading({
  title,
  subtitle,
  children,
}: {
  title: string
  subtitle: string
  children?: ReactNode
}) {
  return (
    <div className="row heading">
      <div>
        <h1>{title}</h1>
        <p className="muted">{subtitle}</p>
      </div>
      {children}
    </div>
  )
}

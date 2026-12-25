import { useState } from 'react'
import { Truck, Plus, Pencil, Trash2 } from 'lucide-react'
import {
  User,
  Supplier,
  label,
  form,
  api,
  useTask,
  useData,
  Notice,
  Wait,
  Badge,
  Modal,
  Heading,
} from './shared'

type Employee = User & { is_active: boolean }
type Company = { name: string; tax_number: string; email: string; phone: string }
export function Directory({
  page,
  user,
  vendors,
  refresh,
}: {
  page: string
  user: User
  vendors: Supplier[]
  refresh: () => void
}) {
  const employee = page === 'Employees',
    company = page === 'Company',
    admin = user.role === 'ADMIN'
  const [open, show] = useState(false),
    [person, setPerson] = useState<Employee>(),
    [vendor, setVendor] = useState<Supplier>()
  const [tax, number] = useState(''),
    [found, lookup] = useState<string | null>(),
    [saved, save] = useState(false)
  const task = useTask()
  const { data, error } = useData<Employee[] | Company | Supplier[]>(page.toLowerCase())
  const start = (p?: Employee, v?: Supplier) => {
    task.clear()
    setPerson(p)
    setVendor(v)
    number(v?.tax_number || '')
    lookup(undefined)
    show(true)
  }
  if (!data) return <Wait error={error} />
  const profile = data as Company
  function contact(c?: Supplier | Company) {
    return (
      <div className="grid">
        <label>
          Email
          <input type="email" name="email" defaultValue={c?.email || ''} />
        </label>
        <label>
          Phone
          <input name="phone" defaultValue={c?.phone || ''} />
        </label>
      </div>
    )
  }
  return (
    <>
      <Heading
        title={page}
        subtitle={
          company
            ? 'Organization details and your account.'
            : employee
              ? 'Control access to your company workspace.'
              : 'Suppliers linked to this company.'
        }
      >
        {admin && !company && (
          <button className="primary" onClick={() => start()}>
            <Plus />
            {employee ? 'Add employee' : 'Link supplier'}
          </button>
        )}
      </Heading>
      {!open && <Notice error={task.error} />}
      {company ? (
        <div className="reports">
          <form
            className="panel pad"
            onChange={() => save(false)}
            onSubmit={(e) => {
              const values = form(e)
              task.run(async () => {
                await api('company', 'PUT', values)
                save(true)
                refresh()
              })
            }}
          >
            <h2>Company profile</h2>
            <label>
              Name
              <input name="name" required defaultValue={profile.name} />
            </label>
            <label>
              Tax number
              <input disabled value={profile.tax_number} />
            </label>
            {contact(profile)}
            <button className="primary" disabled={task.busy}>
              {saved ? 'Saved' : 'Save changes'}
            </button>
          </form>
          <section className="panel pad">
            <h2>My account</h2>
            <p>{user.full_name}</p>
            <p>{user.email}</p>
            <Badge state={user.role} />
          </section>
        </div>
      ) : (
        <section className="panel scroll">
          {!(Array.isArray(data) && data.length) ? (
            <div className="empty">
              <Truck />
              <h3>No suppliers linked</h3>
              <p>
                {admin
                  ? 'Link a supplier by tax number to enable uploads.'
                  : 'Your administrator can add suppliers here.'}
              </p>
            </div>
          ) : employee ? (
            <table>
              <thead>
                <tr>
                  <th>Employee</th>
                  <th>Email</th>
                  <th>Role</th>
                  <th>Access</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {(data as Employee[]).map((p) => (
                  <tr key={p.employee_id}>
                    <td>
                      <strong>{p.full_name}</strong>
                    </td>
                    <td>{p.email}</td>
                    <td>{label(p.role)}</td>
                    <td>
                      <Badge state={p.is_active ? 'ACTIVE' : 'INACTIVE'} />
                    </td>
                    <td>
                      <button onClick={() => start(p)}>
                        <Pencil />
                        Edit
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>Supplier</th>
                  <th>Tax number</th>
                  <th>Contact</th>
                  <th>Address</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {vendors.map((v) => (
                  <tr key={v.supplier_id}>
                    <td>
                      <strong>{v.name}</strong>
                      {v.shared && <small>Shared profile</small>}
                    </td>
                    <td>{v.tax_number}</td>
                    <td>
                      {v.email || '—'}
                      <small>{v.phone}</small>
                    </td>
                    <td>{[v.street, v.city, v.country].filter(Boolean).join(', ') || '—'}</td>
                    <td>
                      {admin && (
                        <div className="actions">
                          {!v.shared && (
                            <button onClick={() => start(undefined, v)}>
                              <Pencil />
                              Edit
                            </button>
                          )}
                          <button
                            className="icon"
                            title="Remove link"
                            aria-label={'Unlink ' + v.name}
                            onClick={() => {
                              if (confirm('Remove the link to ' + v.name + '?'))
                                task.run(async () => {
                                  await api('suppliers/' + v.supplier_id, 'DELETE')
                                  refresh()
                                })
                            }}
                          >
                            <Trash2 />
                          </button>
                        </div>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
      )}
      {open && (
        <Modal
          title={
            employee
              ? person
                ? 'Edit employee'
                : 'Add employee'
              : vendor
                ? 'Edit contact'
                : 'Link supplier'
          }
          close={() => show(false)}
        >
          {employee ? (
            <form
              onSubmit={(e) => {
                const values = form(e)
                task.run(async () => {
                  await api(
                    person ? 'employees/' + person.employee_id : 'employees',
                    person ? 'PUT' : 'POST',
                    { ...values, is_active: values.active === 'yes' },
                  )
                  show(false)
                  refresh()
                })
              }}
            >
              <label>
                Full name
                <input name="full_name" required defaultValue={person?.full_name} />
              </label>
              <label>
                Work email
                <input type="email" name="email" required defaultValue={person?.email} />
              </label>
              <div className="grid">
                <label>
                  Role
                  <select name="role" defaultValue={person?.role || 'UPLOADER'}>
                    {['UPLOADER', 'REVIEWER', 'ADMIN'].map((r) => (
                      <option key={r} value={r}>
                        {label(r)}
                      </option>
                    ))}
                  </select>
                </label>
                <label>
                  Access
                  <select name="active" defaultValue={person && !person.is_active ? 'no' : 'yes'}>
                    <option value="yes">Active</option>
                    <option value="no">Inactive</option>
                  </select>
                </label>
              </div>
              <label>
                {person ? 'New password (optional)' : 'Password'}
                <input
                  type="password"
                  name="password"
                  autoComplete="new-password"
                  minLength={8}
                  required={!person}
                />
              </label>
              <button className="primary wide" disabled={task.busy}>
                Save employee
              </button>
            </form>
          ) : (
            <form
              onSubmit={(e) => {
                const values = form(e)
                task.run(async () => {
                  if (!vendor && found === undefined) {
                    const result = await api<{ name: string } | null>(
                      'suppliers/lookup?tax=' + encodeURIComponent(tax),
                    )
                    lookup(result?.name || null)
                    return
                  }
                  await api(
                    vendor ? 'suppliers/' + vendor.supplier_id : 'suppliers',
                    vendor ? 'PUT' : 'POST',
                    { ...values, name: vendor?.name || found || values.name, tax_number: tax },
                  )
                  show(false)
                  refresh()
                })
              }}
            >
              <label>
                Supplier tax number
                <input
                  value={tax}
                  required
                  disabled={!!vendor}
                  onChange={(e) => {
                    number(e.target.value)
                    lookup(undefined)
                  }}
                />
              </label>
              {found ? (
                <p>
                  Link your company to <strong>{found}</strong>?
                </p>
              ) : (
                (found === null || vendor) && (
                  <>
                    <label>
                      Supplier name
                      <input disabled={!!vendor} defaultValue={vendor?.name} name="name" required />
                    </label>
                    {contact(vendor)}
                    <label>
                      Street
                      <input name="street" defaultValue={vendor?.street || ''} />
                    </label>
                    <div className="grid">
                      <label>
                        City
                        <input name="city" defaultValue={vendor?.city || ''} />
                      </label>
                      <label>
                        Country
                        <input name="country" defaultValue={vendor?.country || ''} />
                      </label>
                    </div>
                  </>
                )
              )}
              <button className="primary wide" disabled={task.busy}>
                {vendor
                  ? 'Save contact'
                  : found
                    ? 'Confirm link'
                    : found === null
                      ? 'Create and link'
                      : 'Look up supplier'}
              </button>
            </form>
          )}
          <Notice error={task.error} />
        </Modal>
      )}
    </>
  )
}

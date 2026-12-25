import { useState, useEffect } from 'react'
import {
  LayoutDashboard,
  Files,
  Users,
  Building2,
  Truck,
  LogOut,
  ArrowRight,
  FileText,
  UploadCloud,
  Check,
  ChevronRight,
  Menu,
  RefreshCw,
  Eye,
  EyeOff,
} from 'lucide-react'
import { Go, User, Supplier, label, form, api, useTask, useData, Notice, Brand } from './shared'
import { createRoot } from 'react-dom/client'
import { Directory } from './directory'
import { Documents, Dashboard, Upload } from './overview'
import { RecordPage } from './records'
import '@fontsource-variable/inter'
import './style.css'

function Login({ done }: { done: (u: User) => void }) {
  const [create, toggle] = useState(false),
    [show, reveal] = useState(false)
  const t = useTask()
  return (
    <div className="auth">
      <aside>
        <Brand />
        <div className="pitch">
          <div className="art" aria-hidden="true">
            <div className="orbit" />
            <div className="page back" />
            <div className="page mid" />
            <div className="page front">
              <FileText size={34} />
              <i />
              <i />
              <i />
              <i />
            </div>
            <div className="seal">
              <Check size={36} strokeWidth={3} />
            </div>
          </div>
          <h1>
            Every document.
            <br />
            One clear decision.
          </h1>
          <p>From invoice capture to final approval, keep your purchasing records in one place.</p>
        </div>
        <small>DOCFLOW &nbsp; / &nbsp; DOCUMENT MANAGEMENT</small>
      </aside>
      <main>
        <div className="mobile">
          <Brand />
        </div>
        <form
          key={String(create)}
          onSubmit={(e) => {
            const values = form(e)
            t.run(async () => done(await api<User>(create ? 'register' : 'login', 'POST', values)))
          }}
        >
          <div className="eyebrow">{create ? 'New workspace' : 'Workspace access'}</div>
          <h1>{create ? 'Register a company' : 'Welcome back'}</h1>
          <p className="muted">
            {create
              ? 'Create your company and its first administrator.'
              : 'Sign in to your DocFlow AI workspace.'}
          </p>
          {create && (
            <>
              <label>
                Company name
                <input required name="company" />
              </label>
              <label>
                Company tax number
                <input required name="tax_number" />
              </label>
              <label>
                Administrator name
                <input required name="full_name" autoComplete="name" />
              </label>
            </>
          )}
          <label>
            Work email
            <input
              type="email"
              name="email"
              placeholder="name@company.com"
              autoComplete="username"
              required
            />
          </label>
          <label>
            Password
            <div className="password">
              <input
                name="password"
                type={show ? 'text' : 'password'}
                minLength={create ? 8 : 1}
                autoComplete={create ? 'new-password' : 'current-password'}
                required
                placeholder={create ? 'At least 8 characters' : 'Enter your password'}
              />
              <button
                type="button"
                className="icon"
                aria-label={show ? 'Hide password' : 'Show password'}
                onClick={() => reveal(!show)}
              >
                {show ? <EyeOff /> : <Eye />}
              </button>
            </div>
          </label>
          <Notice error={t.error} />
          <button disabled={t.busy} className="primary wide">
            {t.busy ? 'Please wait…' : create ? 'Create workspace' : 'Sign in'}
            <ArrowRight />
          </button>
          <p className="center">
            {create ? 'Already registered?' : 'New to DocFlow AI?'}{' '}
            <button
              type="button"
              className="link"
              onClick={() => {
                t.clear()
                toggle(!create)
              }}
            >
              {create ? 'Sign in' : 'Register a company'}
            </button>
          </p>
        </form>
      </main>
    </div>
  )
}

function Workspace({ user, change }: { user: User; change: (u: User | null) => void }) {
  const admin = user.role === 'ADMIN',
    upload = user.role === 'UPLOADER'
  const home = admin ? 'Dashboard' : 'Documents'
  const [path, setPath] = useState(location.hash.slice(1) || home),
    [nav, menu] = useState(false),
    [adding, add] = useState(false),
    [version, bump] = useState(0)
  const refresh = () => bump((v) => v + 1)
  const go: Go = (s) => {
    location.hash = s
    menu(false)
  }
  useEffect(() => {
    function route() {
      setPath(location.hash.slice(1) || home)
      window.scrollTo(0, 0)
    }
    window.addEventListener('hashchange', route)
    return () => window.removeEventListener('hashchange', route)
  }, [home])
  const sections = [
    { name: 'Dashboard', icon: LayoutDashboard, admin: true },
    { name: 'Documents', icon: Files },
    { name: 'Suppliers', icon: Truck },
    { name: 'Employees', icon: Users, admin: true },
    { name: 'Company', icon: Building2, admin: true },
  ].filter((x) => admin || !x.admin)
  const detail = path.startsWith('document/'),
    active = detail ? 'Documents' : sections.find((x) => x.name === path)?.name || home
  const vendors = useData<Supplier[]>('suppliers', version)
  const t = useTask()
  const logout = () =>
    t.run(async () => {
      await api('logout', 'POST')
      go('')
      change(null)
    })
  return (
    <div className="layout">
      {nav && <div className="shade" onClick={() => menu(false)} />}
      <aside className={'sidebar ' + (nav ? 'open' : '')}>
        <Brand />
        <div className="tenant">
          <Building2 />
          <div>
            <small>Workspace</small>
            <strong>{user.company}</strong>
          </div>
        </div>
        <nav>
          {sections.map((s) => (
            <button
              key={s.name}
              className={active === s.name ? 'active' : ''}
              onClick={() => go(s.name)}
            >
              <s.icon />
              {s.name}
            </button>
          ))}
        </nav>
        <div className="profile">
          <span className="avatar">
            {user.full_name
              .split(' ')
              .slice(0, 2)
              .map((w) => w[0])
              .join('')}
          </span>
          <span title={user.email}>
            <strong>{user.full_name}</strong>
            <small>{label(user.role)}</small>
          </span>
          <button className="icon" onClick={logout} aria-label="Sign out" title="Sign out">
            <LogOut />
          </button>
        </div>
      </aside>
      <main className="work">
        <header className="top">
          <div className="trail">
            <button aria-label="Open navigation" className="icon mobile" onClick={() => menu(true)}>
              <Menu />
            </button>
            <span>Workspace</span>
            <ChevronRight />
            {active}
          </div>
          <div className="actions">
            <button className="icon" title="Refresh" aria-label="Refresh" onClick={refresh}>
              <RefreshCw />
            </button>
            {upload && !detail && (
              <button className="primary" onClick={() => add(true)}>
                <UploadCloud />
                Upload document
              </button>
            )}
          </div>
        </header>
        <div className="content">
          <Notice error={t.error || vendors.error} />
          {vendors.data &&
            (detail ? (
              <RecordPage
                key={path + ':' + version}
                did={Number(path.split('/')[1])}
                user={user}
                vendors={vendors.data}
                go={go}
              />
            ) : active === 'Dashboard' ? (
              <Dashboard vendors={vendors.data} go={go} version={version} />
            ) : active === 'Documents' ? (
              <Documents go={go} version={version} role={user.role} />
            ) : (
              <Directory
                key={active + version}
                page={active}
                user={user}
                vendors={vendors.data}
                refresh={() =>
                  t.run(async () => {
                    change(await api<User>('me'))
                    refresh()
                  })
                }
              />
            ))}
          {adding && vendors.data && <Upload vendors={vendors.data} close={() => add(false)} go={go} />}
        </div>
      </main>
    </div>
  )
}
function App() {
  const [user, set] = useState<User | null | undefined>()
  useEffect(() => {
    api<User>('me')
      .then(set)
      .catch(() => set(null))
    const expire = () => set(null)
    window.addEventListener('expired', expire)
    return () => window.removeEventListener('expired', expire)
  }, [])
  if (user === undefined) return <p className="pad">Opening workspace…</p>
  return user ? (
    <Workspace user={user} change={set} />
  ) : (
    <Login
      done={(u) => {
        location.hash = ''
        set(u)
      }}
    />
  )
}
createRoot(document.getElementById('root')!).render(<App />)

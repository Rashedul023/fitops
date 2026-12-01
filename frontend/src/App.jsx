import { useCallback, useEffect, useState } from 'react';
import { api } from './api.js';
import { activeUntil, longDate } from './format.js';
import Auth from './pages/Auth.jsx';
import Bookings from './pages/Bookings.jsx';
import Notifications from './pages/Notifications.jsx';
import Plans from './pages/Plans.jsx';
import Timetable from './pages/Timetable.jsx';

const TABS = [
  ['classes', 'Classes'],
  ['plans', 'Membership'],
  ['bookings', 'My bookings'],
  ['notes', 'Notifications'],
];

export default function App() {
  const [token, setToken] = useState(() => localStorage.getItem('fitops_token'));
  const [tab, setTab] = useState('classes');
  const [me, setMe] = useState(null);
  const [subs, setSubs] = useState([]);
  const [toast, setToast] = useState(null);

  // stable functions, so pages do not reload their data on every render
  const notify = useCallback((text, error = false) => setToast({ text, error, id: Date.now() }), []);
  const logout = useCallback(() => {
    localStorage.removeItem('fitops_token');
    setToken(null);
    setMe(null);
    setSubs([]);
  }, []);
  const loadPlan = useCallback(
    () => api('/api/subscriptions/me', { token }).then(setSubs).catch(() => {}),
    [token],
  );

  useEffect(() => {
    if (!token) return;
    // log out only when the token is rejected, not when a service is briefly down
    api('/api/members/me', { token }).then(setMe).catch((e) => e.status === 401 && logout());
    loadPlan();
  }, [token, logout, loadPlan]);

  useEffect(() => {
    if (!toast) return undefined;
    const timer = setTimeout(() => setToast(null), 4500);
    return () => clearTimeout(timer);
  }, [toast]);

  if (!token) {
    return (
      <Auth
        onLogin={(t) => {
          localStorage.setItem('fitops_token', t);
          setToken(t);
        }}
      />
    );
  }

  const until = activeUntil(subs);
  const goToPlans = () => setTab('plans');

  return (
    <div className="app">
      <header className="topbar">
        <div className="topbar-inner">
          <span className="wordmark">FitOps</span>
          <nav className="tabs" aria-label="Main">
            {TABS.map(([key, label]) => (
              <button key={key} className="tab" aria-current={tab === key ? 'page' : undefined}
                      onClick={() => setTab(key)}>
                {label}
              </button>
            ))}
          </nav>
          <div className="who">
            {me && <span className="who-name">{me.name}</span>}
            <button className="link-button" onClick={logout}>Log out</button>
          </div>
        </div>
      </header>

      {tab !== 'plans' && (
        <div className={until ? 'plan-strip active' : 'plan-strip none'}>
          <div className="plan-strip-inner">
            {until ? (
              <p>Membership active until {longDate(until)}</p>
            ) : (
              <>
                <p>You have no active membership. Classes need a plan.</p>
                <button className="strip-button" onClick={goToPlans}>See plans</button>
              </>
            )}
          </div>
        </div>
      )}

      <main className="page">
        {tab === 'classes' && <Timetable token={token} hasPlan={Boolean(until)} notify={notify} goToPlans={goToPlans} />}
        {tab === 'plans' && <Plans token={token} subs={subs} until={until} notify={notify} onBought={loadPlan} />}
        {tab === 'bookings' && <Bookings token={token} notify={notify} goToClasses={() => setTab('classes')} />}
        {tab === 'notes' && <Notifications token={token} />}
      </main>

      <div className="toast-zone" aria-live="polite">
        {toast && <div key={toast.id} className={toast.error ? 'toast error' : 'toast'}>{toast.text}</div>}
      </div>
    </div>
  );
}

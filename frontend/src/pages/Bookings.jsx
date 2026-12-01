import { useCallback, useEffect, useState } from 'react';
import { api } from '../api.js';
import { clock, dayKey, dayNumber, isToday, todayKey, weekday } from '../format.js';

const STATUS = { booked: 'Booked', attended: 'Attended', cancelled: 'Cancelled' };

export default function Bookings({ token, notify, goToClasses }) {
  const [rows, setRows] = useState(null);
  const [busy, setBusy] = useState(null);

  const load = useCallback(
    () => api('/api/classes/bookings/me', { token })
      .then(setRows)
      .catch((e) => { notify(e.message, true); setRows((r) => r ?? []); }),
    [token, notify],
  );
  useEffect(() => { load(); }, [load]);

  if (rows === null) return <p className="quiet">Loading your bookings…</p>;

  const today = todayKey();
  const upcoming = rows
    .filter((b) => b.status === 'booked' && dayKey(b.starts_at) >= today)
    .sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
  const past = rows.filter((b) => !upcoming.includes(b));

  const act = async (b, action, done) => {
    setBusy(b.id);
    try {
      await api(`/api/classes/bookings/${b.id}/${action}`, { method: 'POST', token });
      notify(done);
      await load();
    } catch (e) {
      notify(e.message, true);
    } finally {
      setBusy(null);
    }
  };

  const row = (b, withActions) => (
    <li key={b.id} className="booking">
      <div className="date-block" aria-hidden="true">
        <span className="date-day">{isToday(b.starts_at) ? 'Today' : weekday(b.starts_at)}</span>
        <span className="date-num">{dayNumber(b.starts_at)}</span>
      </div>
      <div className="booking-body">
        <h3>{b.title}</h3>
        <p>{clock(b.starts_at)} in {b.location}</p>
      </div>
      <span className={`chip ${b.status}`}>{STATUS[b.status]}</span>
      {withActions && (
        <div className="booking-actions">
          {isToday(b.starts_at) && (
            <button className="primary" disabled={busy === b.id}
                    onClick={() => act(b, 'check-in', `Checked in to ${b.title}. Have a good session.`)}>
              Check in
            </button>
          )}
          {new Date(b.starts_at) > new Date() && (
            <button className="secondary" disabled={busy === b.id}
                    onClick={() => act(b, 'cancel', `Booking for ${b.title} cancelled.`)}>
              Cancel
            </button>
          )}
        </div>
      )}
    </li>
  );

  return (
    <section aria-labelledby="bookings-title">
      <h1 id="bookings-title" className="page-title">My bookings</h1>

      <h2 className="section-title">Coming up</h2>
      {upcoming.length === 0 ? (
        <p className="empty">
          Nothing booked yet.{' '}
          <button className="link-button" onClick={goToClasses}>Find a class</button>
        </p>
      ) : (
        <ul className="booking-list">{upcoming.map((b) => row(b, true))}</ul>
      )}

      {past.length > 0 && (
        <>
          <h2 className="section-title">Earlier</h2>
          <ul className="booking-list muted">{past.map((b) => row(b, false))}</ul>
        </>
      )}
    </section>
  );
}

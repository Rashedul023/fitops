import { useCallback, useEffect, useState } from 'react';
import { api } from '../api.js';
import { clock, dayKey, dayNumber, isToday, longDate, weekday } from '../format.js';

export default function Timetable({ token, hasPlan, notify, goToPlans }) {
  const [sessions, setSessions] = useState(null);
  const [mine, setMine] = useState([]);
  const [day, setDay] = useState(null);
  const [busy, setBusy] = useState(null);

  const load = useCallback(async () => {
    try {
      const [schedule, bookings] = await Promise.all([
        api('/api/classes/sessions'),
        api('/api/classes/bookings/me', { token }),
      ]);
      setSessions(schedule);
      setMine(bookings);
    } catch (e) {
      notify(e.message, true);
      setSessions((current) => current ?? []);
    }
  }, [token, notify]);

  useEffect(() => { load(); }, [load]);

  if (sessions === null) return <p className="quiet">Loading the timetable…</p>;

  // one entry per day that has classes, in order
  const days = [...new Map(sessions.map((s) => [dayKey(s.starts_at), s.starts_at])).entries()];
  if (days.length === 0) return <p className="empty">No classes are scheduled for the next 7 days.</p>;

  const current = days.some(([k]) => k === day) ? day : days[0][0];
  const onDay = sessions.filter((s) => dayKey(s.starts_at) === current);
  const booked = new Set(mine.filter((b) => b.status !== 'cancelled').map((b) => b.session_id));

  const book = async (s) => {
    setBusy(s.id);
    try {
      await api(`/api/classes/sessions/${s.id}/book`, { method: 'POST', token });
      notify(`Booked ${s.title} at ${clock(s.starts_at)}. Your confirmation is in Notifications.`);
      await load();
    } catch (e) {
      notify(e.message, true);
    } finally {
      setBusy(null);
    }
  };

  return (
    <section aria-labelledby="timetable-title">
      <h1 id="timetable-title" className="page-title">{longDate(days.find(([k]) => k === current)[1])}</h1>

      <div className="daystrip" role="tablist" aria-label="Choose a day">
        {days.map(([key, iso]) => (
          <button key={key} role="tab" aria-selected={key === current} className="day" onClick={() => setDay(key)}>
            <span className="day-name">{isToday(iso) ? 'Today' : weekday(iso)}</span>
            <span className="day-num">{dayNumber(iso)}</span>
          </button>
        ))}
      </div>

      <ol className="timetable">
        {onDay.map((s) => {
          const taken = s.capacity - s.spots_left;
          const share = Math.min(taken / s.capacity, 1);
          const full = s.spots_left <= 0;
          const almost = !full && share >= 0.75;
          return (
            <li key={s.id} className="slot">
              <time className="slot-time" dateTime={s.starts_at}>{clock(s.starts_at)}</time>
              <div className="slot-body">
                <h2>{s.title}</h2>
                <p>With {s.trainer} in {s.location}, {s.duration_min} minutes</p>
              </div>
              <div className="slot-fill">
                <div className="bar" aria-hidden="true">
                  <span className={full ? 'full' : almost ? 'almost' : ''} style={{ width: `${share * 100}%` }} />
                </div>
                <span className={almost || full ? 'spots warn' : 'spots'}>
                  {full ? 'Class is full' : `${s.spots_left} of ${s.capacity} spots left`}
                </span>
              </div>
              <div className="slot-action">
                {booked.has(s.id) ? (
                  <span className="chip booked">You're booked</span>
                ) : full ? null : !hasPlan ? (
                  <button className="secondary" onClick={goToPlans}>Get a plan</button>
                ) : (
                  <button className="primary" disabled={busy === s.id} onClick={() => book(s)}>
                    {busy === s.id ? 'Booking…' : 'Book'}
                  </button>
                )}
              </div>
            </li>
          );
        })}
      </ol>
    </section>
  );
}

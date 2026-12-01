import { useEffect, useState } from 'react';
import { api } from '../api.js';
import { timeAgo } from '../format.js';

const TITLES = {
  'payment.succeeded': 'Payment received',
  'booking.created': 'Class booked',
  'booking.cancelled': 'Booking cancelled',
  'booking.attended': 'Checked in',
};

export default function Notifications({ token }) {
  const [items, setItems] = useState(null);

  useEffect(() => {
    const load = () => api('/api/notifications/me', { token }).then(setItems).catch(() => setItems((i) => i ?? []));
    load();
    const timer = setInterval(load, 3000); // notifications arrive in the background
    return () => clearInterval(timer);
  }, [token]);

  return (
    <section aria-labelledby="notes-title">
      <h1 id="notes-title" className="page-title">Notifications</h1>
      {items === null && <p className="quiet">Loading…</p>}
      {items?.length === 0 && <p className="empty">Confirmations for payments and bookings will appear here.</p>}
      {items?.length > 0 && (
        <ol className="notes">
          {items.map((n, i) => (
            <li key={`${n.sent_at}-${i}`} className={`note ${n.type.replace('.', '-')}`}>
              <div className="note-head">
                <h2>{TITLES[n.type] ?? n.type}</h2>
                <time dateTime={n.sent_at}>{timeAgo(n.sent_at)}</time>
              </div>
              <p>{n.message}</p>
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}

import { useEffect, useState } from 'react';
import { api } from '../api.js';
import { longDate, money, shortDate } from '../format.js';

export default function Plans({ token, subs, until, notify, onBought }) {
  const [plans, setPlans] = useState([]);
  const [busy, setBusy] = useState(null);

  useEffect(() => {
    api('/api/plans').then(setPlans).catch((e) => notify(e.message, true));
  }, [notify]);

  const perDay = (p) => Math.round(p.price / p.duration_days);
  const cheapest = plans.length ? Math.min(...plans.map(perDay)) : null;

  const buy = async (p) => {
    setBusy(p.id);
    try {
      const { subscription } = await api('/api/subscriptions', { method: 'POST', body: { plan_id: p.id }, token });
      notify(`${p.name} plan bought. It runs until ${longDate(subscription.end_date)}.`);
      await onBought();
    } catch (e) {
      notify(e.message, true);
    } finally {
      setBusy(null);
    }
  };

  return (
    <section aria-labelledby="plans-title">
      <h1 id="plans-title" className="page-title">Membership</h1>
      <p className="lead">
        {until
          ? `Your membership runs until ${longDate(until)}. A new plan starts the day after, so no days are lost.`
          : 'Pick a plan to start booking classes. This is a demo payment, so no card is charged.'}
      </p>

      <div className="plans">
        {plans.map((p) => (
          <article key={p.id} className={perDay(p) === cheapest ? 'plan best' : 'plan'}>
            <h2>{p.name}</h2>
            <p className="plan-price">
              <span className="plan-amount">{money(p.price)}</span> {p.currency}
            </p>
            <p className="plan-meta">
              {p.duration_days} days, about {perDay(p)} {p.currency} a day
              {perDay(p) === cheapest && <span className="best-note">Lowest daily price</span>}
            </p>
            <button className="primary wide" disabled={busy !== null} onClick={() => buy(p)}>
              {busy === p.id ? 'Paying…' : `Buy ${p.name}`}
            </button>
          </article>
        ))}
      </div>

      <h2 className="section-title">Your plans</h2>
      {subs.length === 0 ? (
        <p className="empty">Plans you buy will be listed here.</p>
      ) : (
        <table className="history">
          <thead>
            <tr><th scope="col">Plan</th><th scope="col">From</th><th scope="col">To</th></tr>
          </thead>
          <tbody>
            {subs.map((s) => (
              <tr key={s.id}>
                <td>{s.plan_name}</td>
                <td>{shortDate(s.start_date)}</td>
                <td>{shortDate(s.end_date)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}

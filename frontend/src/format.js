// Small date and number helpers. All dates are shown in the browser's local time.

const pad = (n) => String(n).padStart(2, '0');

// "2026-12-07" for any ISO timestamp or Date, in local time
export const dayKey = (value) => {
  const d = new Date(value);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

export const todayKey = () => dayKey(new Date());
export const isToday = (iso) => dayKey(iso) === todayKey();

export const clock = (iso) => {
  const d = new Date(iso);
  return `${pad(d.getHours())}:${pad(d.getMinutes())}`;
};

export const weekday = (iso) => new Date(iso).toLocaleDateString('en-GB', { weekday: 'short' });
export const dayNumber = (iso) => new Date(iso).getDate();
export const longDate = (value) =>
  new Date(value).toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' });
export const shortDate = (value) =>
  new Date(value).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });

export const money = (amount) => Number(amount).toLocaleString('en-US', { maximumFractionDigits: 0 });

export const timeAgo = (iso) => {
  const seconds = (Date.now() - new Date(iso).getTime()) / 1000;
  if (seconds < 60) return 'Just now';
  if (seconds < 3600) return `${Math.floor(seconds / 60)} min ago`;
  if (seconds < 86400) return `${Math.floor(seconds / 3600)} h ago`;
  return shortDate(iso);
};

// Last day of the membership that covers today, or null.
// Plans bought back to back extend each other, so take the latest end date.
export const activeUntil = (subscriptions) => {
  const today = todayKey();
  if (!subscriptions.some((s) => s.start_date <= today && today <= s.end_date)) return null;
  return subscriptions.reduce((last, s) => (s.end_date > last ? s.end_date : last), today);
};

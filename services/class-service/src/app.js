import express from 'express';
import { requireMember } from './auth.js';
import { dbOk, pool } from './db.js';
import { log } from './logger.js';
import { hasActivePlan, MembershipUnavailable } from './membership.js';
import { bookings, checkins, metricsMiddleware, register } from './metrics.js';
import { clearCachedSchedule, getCachedSchedule, publish, setCachedSchedule } from './redis.js';

const SERVICE = process.env.SERVICE_NAME || 'class-service';
const VERSION = process.env.APP_VERSION || 'dev';
const GYM_TZ = process.env.GYM_TIMEZONE || 'Asia/Dhaka';

// "Tue, 1 Dec, 18:00" in the gym's local time, for notification messages
const localTime = (date) => new Date(date).toLocaleString('en-GB', {
  timeZone: GYM_TZ, weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit',
});

export const app = express();
app.disable('x-powered-by');
app.use(express.json({ limit: '10kb' }));
app.use(metricsMiddleware);

// ---------- platform endpoints ----------
app.get('/healthz', (req, res) => res.json({ status: 'ok' }));

app.get('/readyz', async (req, res) => {
  if (!(await dbOk())) return res.status(503).json({ status: 'database unavailable' });
  return res.json({ status: 'ready' });
});

app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.send(await register.metrics());
});

app.get('/version', (req, res) => res.json({ service: SERVICE, version: VERSION }));

// ---------- schedule ----------
const classes = express.Router();

classes.get('/sessions', async (req, res) => {
  const cached = await getCachedSchedule();
  if (cached) return res.json(cached);

  const { rows } = await pool.query(
    `SELECT s.id, s.title, t.name AS trainer, s.starts_at, s.duration_min, s.location,
            s.capacity,
            s.capacity - count(b.id) FILTER (WHERE b.status <> 'cancelled') AS spots_left
     FROM sessions s
     JOIN trainers t ON t.id = s.trainer_id
     LEFT JOIN bookings b ON b.session_id = s.id
     WHERE s.starts_at > now() AND s.starts_at < now() + interval '7 days'
     GROUP BY s.id, t.name
     ORDER BY s.starts_at`,
  );
  await setCachedSchedule(rows);
  return res.json(rows);
});

// ---------- booking ----------
classes.post('/sessions/:id/book', requireMember, async (req, res) => {
  const sessionId = Number(req.params.id);
  if (!Number.isInteger(sessionId)) return res.status(400).json({ detail: 'bad session id' });

  // 1. ask membership-service (direct call) before touching our own data
  try {
    if (!(await hasActivePlan(req.memberId))) {
      bookings.inc({ result: 'no_plan' });
      return res.status(403).json({ detail: 'you need an active membership plan to book' });
    }
  } catch (err) {
    if (!(err instanceof MembershipUnavailable)) throw err;
    bookings.inc({ result: 'dependency_down' });
    log.error(`membership check failed: ${err.message}`);
    return res.status(503).json({ detail: 'membership check unavailable, try again shortly' });
  }

  // 2. check capacity and insert in ONE transaction.
  // "FOR UPDATE" locks the session row, so two people cannot take the last spot together.
  const db = await pool.connect();
  let booking;
  let session;
  try {
    await db.query('BEGIN');
    session = (await db.query('SELECT * FROM sessions WHERE id = $1 FOR UPDATE', [sessionId])).rows[0];
    if (!session) {
      await db.query('ROLLBACK');
      return res.status(404).json({ detail: 'session not found' });
    }
    if (new Date(session.starts_at) <= new Date()) {
      await db.query('ROLLBACK');
      return res.status(409).json({ detail: 'this class has already started' });
    }
    const taken = Number((await db.query(
      "SELECT count(*) FROM bookings WHERE session_id = $1 AND status <> 'cancelled'",
      [sessionId],
    )).rows[0].count);
    if (taken >= session.capacity) {
      await db.query('ROLLBACK');
      bookings.inc({ result: 'full' });
      return res.status(409).json({ detail: 'class is full' });
    }
    booking = (await db.query(
      'INSERT INTO bookings (session_id, member_id) VALUES ($1, $2) RETURNING *',
      [sessionId, req.memberId],
    )).rows[0];
    await db.query('COMMIT');
  } catch (err) {
    await db.query('ROLLBACK').catch(() => {});
    if (err.code === '23505') { // unique violation: uq_live_booking
      bookings.inc({ result: 'duplicate' });
      return res.status(409).json({ detail: 'you already booked this class' });
    }
    throw err;
  } finally {
    db.release();
  }

  bookings.inc({ result: 'booked' });
  log.info(`member ${req.memberId} booked session ${sessionId} (booking ${booking.id})`);
  await clearCachedSchedule();
  // 3. background work: notification-service picks this up from the stream
  await publish('booking.created', req.memberId,
    `You are booked for ${session.title} on ${localTime(session.starts_at)}.`);
  return res.status(201).json(booking);
});

classes.get('/bookings/me', requireMember, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT b.id, b.status, b.created_at, b.checked_in_at,
            s.id AS session_id, s.title, s.starts_at, s.location
     FROM bookings b JOIN sessions s ON s.id = b.session_id
     WHERE b.member_id = $1
     ORDER BY s.starts_at DESC`,
    [req.memberId],
  );
  res.json(rows);
});

classes.post('/bookings/:id/cancel', requireMember, async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE bookings b SET status = 'cancelled', updated_at = now()
     FROM sessions s
     WHERE b.session_id = s.id AND b.id = $1 AND b.member_id = $2
       AND b.status = 'booked' AND s.starts_at > now()
     RETURNING b.*, s.title`,
    [Number(req.params.id), req.memberId],
  );
  if (!rows[0]) return res.status(404).json({ detail: 'no upcoming booking to cancel' });
  await clearCachedSchedule();
  await publish('booking.cancelled', req.memberId, `Your booking for ${rows[0].title} is cancelled.`);
  return res.json(rows[0]);
});

// Check-in is allowed on the day of the class (gym local time).
classes.post('/bookings/:id/check-in', requireMember, async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE bookings b SET status = 'attended', checked_in_at = now(), updated_at = now()
     FROM sessions s
     WHERE b.session_id = s.id AND b.id = $1 AND b.member_id = $2 AND b.status = 'booked'
       AND (s.starts_at AT TIME ZONE $3)::date = (now() AT TIME ZONE $3)::date
     RETURNING b.*, s.title`,
    [Number(req.params.id), req.memberId, GYM_TZ],
  );
  if (!rows[0]) {
    return res.status(409).json({ detail: 'check-in is only possible on the day of a booked class' });
  }
  checkins.inc();
  await publish('booking.attended', req.memberId, `Welcome! You are checked in to ${rows[0].title}.`);
  return res.json(rows[0]);
});

app.use('/api/classes', classes);

// ---------- errors ----------
app.use((req, res) => res.status(404).json({ detail: 'not found' }));
// Express 5 sends errors from async handlers here automatically
app.use((err, req, res, next) => { // eslint-disable-line no-unused-vars
  log.error(`unhandled error: ${err.message}`, { stack: err.stack });
  res.status(500).json({ detail: 'internal error' });
});

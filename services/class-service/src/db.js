import { readFile } from 'node:fs/promises';
import pg from 'pg';
import { log } from './logger.js';

// A pool replaces broken connections by itself, so a PostgreSQL restart heals.
export const pool = new pg.Pool({
  connectionString: process.env.DATABASE_URL || 'postgresql://localhost:5432/postgres',
  max: 5,
  connectionTimeoutMillis: 3000,
});
// without this an idle connection dropped by the server would crash the process
pool.on('error', (err) => log.error(`idle database connection lost: ${err.message}`));

const GYM_TZ = process.env.GYM_TIMEZONE || 'Asia/Dhaka';

// Weekly timetable: every day these classes run (local gym time).
const TIMETABLE = [
  { title: 'Morning HIIT',    trainer: 'Nadia Rahman',    time: '07:00', minutes: 45, capacity: 15, location: 'Studio A' },
  { title: 'Sunrise Yoga',    trainer: 'Farzana Akter',   time: '09:00', minutes: 60, capacity: 20, location: 'Studio B' },
  { title: 'Strength Basics', trainer: 'Tanvir Hasan',    time: '18:00', minutes: 60, capacity: 12, location: 'Weights Room' },
  { title: 'Evening Zumba',   trainer: 'Rakib Chowdhury', time: '19:30', minutes: 45, capacity: 25, location: 'Studio A' },
];

export async function initDb(retries = 30, delayMs = 2000) {
  const schema = await readFile(new URL('./schema.sql', import.meta.url), 'utf8');
  for (let attempt = 1; attempt <= retries; attempt += 1) {
    try {
      await pool.query(schema);
      log.info('database ready');
      return;
    } catch (err) {
      log.warn(`database not ready (attempt ${attempt}/${retries}): ${err.message}`);
      await new Promise((r) => setTimeout(r, delayMs));
    }
  }
  throw new Error('database not reachable, giving up');
}

// Make sure the next 7 days of classes exist. Safe to run many times:
// UNIQUE (title, starts_at) + ON CONFLICT DO NOTHING never creates duplicates.
export async function ensureSchedule(days = 7) {
  let created = 0;
  for (const c of TIMETABLE) {
    const res = await pool.query(
      `INSERT INTO sessions (title, trainer_id, starts_at, duration_min, capacity, location)
       SELECT $1, t.id, (d::date + $3::time) AT TIME ZONE $7, $4, $5, $6
       FROM trainers t,
            generate_series((now() AT TIME ZONE $7)::date,
                            (now() AT TIME ZONE $7)::date + ($8::int - 1), interval '1 day') AS d
       WHERE t.name = $2
       ON CONFLICT (title, starts_at) DO NOTHING`,
      [c.title, c.trainer, c.time, c.minutes, c.capacity, c.location, GYM_TZ, days],
    );
    created += res.rowCount;
  }
  if (created > 0) log.info(`schedule: created ${created} new sessions`);
  return created;
}

export async function dbOk() {
  try {
    await pool.query('SELECT 1');
    return true;
  } catch {
    return false;
  }
}

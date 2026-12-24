import { app } from './app.js';
import { ensureSchedule, initDb, pool } from './db.js';
import { log } from './logger.js';
import { connectRedis, redis } from './redis.js';

const PORT = Number(process.env.PORT || 8003);

await initDb();
await ensureSchedule();
connectRedis();

// keep a rolling 7-day timetable while the service runs
const scheduleTimer = setInterval(
  () => ensureSchedule().catch((err) => log.error(`schedule refresh failed: ${err.message}`)),
  6 * 60 * 60 * 1000,
);

const server = app.listen(PORT, () => {
  log.info(`class-service ${process.env.APP_VERSION || 'dev'} listening on port ${PORT}`);
});

// Kubernetes sends SIGTERM before stopping a pod: finish open requests, then exit.
async function shutdown(signal) {
  log.info(`${signal} received, shutting down`);
  clearInterval(scheduleTimer);
  server.close(async () => {
    await pool.end().catch(() => {});
    if (redis.isOpen) await redis.quit().catch(() => {});
    log.info('shut down cleanly');
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10000).unref(); // hard stop if something hangs
}
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));

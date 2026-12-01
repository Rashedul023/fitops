import { createClient } from 'redis';
import { log } from './logger.js';
import { cacheLookups, eventsFailed } from './metrics.js';

const STREAM = process.env.EVENT_STREAM || 'fitops-events';
const CACHE_KEY = 'class-service:schedule';
const CACHE_SECONDS = 30;

export const redis = createClient({
  url: process.env.REDIS_URL || 'redis://localhost:6379/0',
  // fail fast while Redis is down instead of queueing commands forever;
  // the client keeps reconnecting in the background
  disableOfflineQueue: true,
  socket: { connectTimeout: 2000, reconnectStrategy: (retries) => Math.min(retries * 200, 3000) },
});
redis.on('error', (err) => log.warn(`redis: ${err.message}`));
redis.on('ready', () => log.info('redis connected'));

export function connectRedis() {
  // do not block startup: the service works without Redis (no cache, no events)
  redis.connect().catch((err) => log.warn(`redis not reachable yet: ${err.message}`));
}

// ---------- schedule cache ----------
export async function getCachedSchedule() {
  try {
    const value = await redis.get(CACHE_KEY);
    cacheLookups.inc({ result: value ? 'hit' : 'miss' });
    return value ? JSON.parse(value) : null;
  } catch {
    cacheLookups.inc({ result: 'error' });
    return null; // fall back to the database
  }
}

export async function setCachedSchedule(data) {
  try {
    await redis.set(CACHE_KEY, JSON.stringify(data), { EX: CACHE_SECONDS });
  } catch { /* cache is optional */ }
}

export async function clearCachedSchedule() {
  try {
    await redis.del(CACHE_KEY);
  } catch { /* expires by itself within 30 s */ }
}

// ---------- events for notification-service ----------
export async function publish(type, memberId, message) {
  try {
    await redis.xAdd(STREAM, '*', { type, member_id: String(memberId), message }, {
      TRIM: { strategy: 'MAXLEN', strategyModifier: '~', threshold: 10000 },
    });
    return true;
  } catch (err) {
    eventsFailed.inc();
    log.error(`could not publish ${type} for member ${memberId}: ${err.message}`);
    return false;
  }
}

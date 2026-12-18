// Checkpoint 3 rehearsal release 2 (#660677)
import client from 'prom-client';
import { log } from './logger.js';

const SERVICE = process.env.SERVICE_NAME || 'class-service';

export const register = new client.Registry();
client.collectDefaultMetrics({ register }); // Node process: memory, CPU, event loop

// Same names and labels as the Python services, so one dashboard fits all.
const requests = new client.Counter({
  name: 'http_requests_total',
  help: 'HTTP requests',
  labelNames: ['service', 'method', 'path', 'status'],
  registers: [register],
});
const latency = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request latency',
  labelNames: ['service', 'method', 'path'],
  registers: [register],
});

export const bookings = new client.Counter({
  name: 'fitops_bookings_total',
  help: 'Booking attempts by result',
  labelNames: ['result'],
  registers: [register],
});
export const checkins = new client.Counter({
  name: 'fitops_checkins_total',
  help: 'Members checked in to a class',
  registers: [register],
});
export const cacheLookups = new client.Counter({
  name: 'fitops_schedule_cache_total',
  help: 'Schedule cache lookups',
  labelNames: ['result'], // hit, miss, error
  registers: [register],
});
export const eventsFailed = new client.Counter({
  name: 'fitops_events_publish_failed_total',
  help: 'Events not published',
  registers: [register],
});

const SKIP = new Set(['/metrics', '/healthz', '/readyz']);

export function metricsMiddleware(req, res, next) {
  const start = process.hrtime.bigint();
  res.on('finish', () => {
    // route template (/api/classes/sessions/:id/book), not the raw URL
    const path = req.route ? `${req.baseUrl}${req.route.path}` : 'unmatched';
    if (SKIP.has(path)) return;
    const seconds = Number(process.hrtime.bigint() - start) / 1e9;
    requests.inc({ service: SERVICE, method: req.method, path, status: res.statusCode });
    latency.observe({ service: SERVICE, method: req.method, path }, seconds);
    log.info(`${req.method} ${req.originalUrl} ${res.statusCode} ${(seconds * 1000).toFixed(1)}ms`);
  });
  next();
}

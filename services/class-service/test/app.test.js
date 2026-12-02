// Unit tests that need no database or Redis: node --test
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

// tests need a secret before the app is loaded (test value only, never used outside tests)
process.env.JWT_SECRET ??= 'test-only-secret-at-least-32-characters-long';
const { app } = await import('../src/app.js');
const { pool } = await import('../src/db.js');
const { requireSecret } = await import('../src/auth.js');

let server;
let base;

before(async () => {
  server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  server.close();
  await pool.end();
});

test('healthz answers ok', async () => {
  const res = await fetch(`${base}/healthz`);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { status: 'ok' });
});

test('metrics are exposed', async () => {
  const text = await (await fetch(`${base}/metrics`)).text();
  assert.match(text, /fitops_bookings_total/);
  assert.match(text, /http_requests_total/);
});

test('booking needs a token', async () => {
  const res = await fetch(`${base}/api/classes/sessions/1/book`, { method: 'POST' });
  assert.equal(res.status, 401);
});

test('booking rejects a forged token', async () => {
  const res = await fetch(`${base}/api/classes/sessions/1/book`, {
    method: 'POST',
    headers: { authorization: 'Bearer not.a.real.token' },
  });
  assert.equal(res.status, 401);
});

test('unknown routes return 404 json', async () => {
  const res = await fetch(`${base}/nope`);
  assert.equal(res.status, 404);
});

test('a missing or short JWT_SECRET is refused', () => {
  assert.throws(() => requireSecret({}), /JWT_SECRET/);
  assert.throws(() => requireSecret({ JWT_SECRET: 'too-short' }), /JWT_SECRET/);
  assert.equal(requireSecret({ JWT_SECRET: 'x'.repeat(32) }), 'x'.repeat(32));
});
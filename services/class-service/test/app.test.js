// Unit tests that need no database or Redis: node --test
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { app } from '../src/app.js';
import { pool } from '../src/db.js';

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

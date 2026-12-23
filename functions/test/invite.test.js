import assert from 'node:assert/strict';
import { test } from 'node:test';
import { serveInvite } from '../src/invite.js';

const stored = {
  id: 'g_1', club: 'KMC', area: 'PECHS', court: 'Maidan · Outdoor', when: 'Tomorrow', time: '11:00 PM',
  duration: '60 min', level: 'Rookie', vibe: 'Social', price: 1875, spots: 3, total: 4,
  createdAt: { toDate: () => new Date('2026-12-23T09:00:00Z') },
  hostUid: 'secret-uid', hostSnapshot: { name: 'Ali Khan', age: 30 }, playerIds: ['me', 'other-uid'],
  playerSnapshots: { 'other-uid': { name: 'Sara' } }, address: 'House 5', pinLat: 24.8, pinLng: 67, mapLink: 'https://maps', totalCost: 7500,
};
async function get(path, method = 'GET') {
  const asked = [], out = { status: 200, headers: {} };
  const db = { doc: (p) => (asked.push(p), { get: async () => ({ exists: p === 'games/g_1', data: () => stored }) }) };
  const res = {
    status(s) { out.status = s; return res; }, set(k, v) { out.headers[k] = v; }, end() {}, json(b) { out.body = b; },
  };
  await serveInvite(db, { method, path }, res);
  return { ...out, asked };
}

test('shows the game without naming anyone or giving the exact place', async () => {
  const { status, body, headers } = await get('/api/game/g_1');
  assert.equal(status, 200);
  assert.deepEqual(body, {
    club: 'KMC', area: 'PECHS', court: 'Maidan · Outdoor', when: 'Tomorrow', time: '11:00 PM', duration: '60 min',
    level: 'Rookie', vibe: 'Social', price: 1875, spots: 3, total: 4, postedAt: '2026-12-23T09:00:00.000Z',
  });
  assert.match(headers['Cache-Control'], /s-maxage/);
});
test('a cancelled game is a 404', async () => assert.equal((await get('/api/game/g_2')).status, 404));
test('ids that could reach another document are refused before any read', async () => {
  for (const id of ['', '..', 'a%2Fb', 'x'.repeat(129), 'a b']) {
    const r = await get(`/api/game/${id}`);
    assert.equal(r.status, 400, id); assert.deepEqual(r.asked, []);
  }
});
test('only GET is answered', async () => assert.equal((await get('/api/game/g_1', 'POST')).status, 405));

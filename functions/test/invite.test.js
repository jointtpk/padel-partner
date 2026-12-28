import assert from 'node:assert/strict';
import { test } from 'node:test';
import { inviteOf, serveInvite } from '../src/invite.js';

const stored = {
  id: 'g_1', club: 'KMC', area: 'PECHS', court: 'Maidan · Outdoor', when: 'Tomorrow', time: '11:00 PM',
  duration: '60 min', level: 'Rookie', vibe: 'Social', price: 1875, spots: 3, total: 4,
  startsAt: Date.parse('2026-12-24T18:00:00Z'), createdAt: { toDate: () => new Date('2026-12-23T09:00:00Z') },
  hostUid: 'secret-uid', hostSnapshot: { name: 'Ali Khan', age: 30 }, playerIds: ['me', 'other-uid'],
  playerSnapshots: { 'other-uid': { name: 'Sara' } }, address: 'House 5', pinLat: 24.8, pinLng: 67, mapLink: 'KMC Padel\nhttps://maps.app.goo.gl/AbC1', totalCost: 7500,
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

test('shows the game without naming anyone', async () => {
  const { status, body, headers } = await get('/api/game/g_1');
  assert.equal(status, 200);
  assert.deepEqual(body, {
    club: 'KMC', area: 'PECHS', court: 'Maidan · Outdoor', when: 'Tomorrow', time: '11:00 PM', duration: '60 min',
    level: 'Rookie', vibe: 'Social', price: 1875, spots: 3, total: 4, startsAt: '2026-12-24T18:00:00.000Z', postedAt: '2026-12-23T09:00:00.000Z',
    mapLink: 'https://maps.app.goo.gl/AbC1', pin: { lat: 24.8, lng: 67 },
  });
  assert.match(headers['Cache-Control'], /s-maxage/);
});
test('only links to a map are shown', () => {
  const link = (mapLink) => inviteOf({ ...stored, mapLink }).mapLink;
  assert.equal(link('http://www.google.com/maps/place/KMC'), 'https://www.google.com/maps/place/KMC');
  for (const other of [null, 'near the park', 'https://evil.test/x', 'https://evil.test/maps.app.goo.gl/x',
    'https://maps.app.goo.gl.evil.test/x', 'https://www.google.com/url?q=x', 'javascript:alert(1)']) {
    assert.equal(link(other), null, String(other));
  }
});
test('a game without a location', () => {
  const { mapLink, pin } = inviteOf({ ...stored, mapLink: null, pinLat: null, pinLng: null });
  assert.deepEqual([mapLink, pin], [null, null]);
});
test('a game from an older app version has no start', () => {
  assert.equal(inviteOf({ ...stored, startsAt: undefined }).startsAt, null);
});
test('a cancelled game is a 404', async () => assert.equal((await get('/api/game/g_2')).status, 404));
test('ids that could reach another document are refused before any read', async () => {
  for (const id of ['', '..', 'a%2Fb', 'x'.repeat(129), 'a b']) {
    const r = await get(`/api/game/${id}`);
    assert.equal(r.status, 400, id); assert.deepEqual(r.asked, []);
  }
});
test('only GET is answered', async () => assert.equal((await get('/api/game/g_1', 'POST')).status, 405));

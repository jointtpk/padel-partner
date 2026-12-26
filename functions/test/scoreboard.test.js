import assert from 'node:assert/strict';
import { test } from 'node:test';
import { scoreboardOf, serveScoreboard } from '../src/scoreboard.js';

const at = (iso) => ({ toDate: () => new Date(iso) });
const team = (id, ...names) => ({ id, players: names.map((name, i) => ({ name, uid: `uid-${id}-${i}`, level: 3 })) });
const base = {
  name: 'Winter Cup', club: 'Padel Up', area: 'DHA', format: 'knockout', startsOn: '2027-01-02', endsOn: '2027-01-03',
  status: 'live', champion: null, standings: [], webScores: true, description: 'Call 0300 1234567',
  organiserUid: 'uid-boss', organiser: { name: 'Hasnain Boss' }, memberUids: ['uid-boss'], registration: 'invite',
  scoring: { bestOf: 3, setTo: 6, deuce: 'golden', decider: 'super' },
  teams: [team('t0', 'Ali Khan', 'Sana Tariq'), team('t1', 'Bilal Ahmed', 'Former player'), team('t2', 'Hina Raza', 'Zara Malik')],
};
const match = (over) => ({
  id: 'k1_0', stage: 'knockout', group: null, round: 1, index: 0, court: 1, startsAt: at('2027-01-02T05:00:00Z'),
  a: 't0', b: 't1', srcA: null, srcB: null, points: '', live: false, result: null, ...over,
});
const one = (over, t = base) => scoreboardOf(t, [match(over)]).matches[0];

test('has first names and nothing else about people', () => {
  const board = scoreboardOf(base, [match()]);
  assert.deepEqual(board.teams, ['Ali & Sana', 'Bilal & Former player', 'Hina & Zara']);
  assert.doesNotMatch(JSON.stringify(board), /uid|Khan|Hasnain|0300|level/);
});

test('calls the score the padel way', () => {
  const call = (points, scoring = {}) => {
    const m = one({ live: true, points }, { ...base, scoring: { ...base.scoring, ...scoring } });
    return [m.sets, m.points, m.note];
  };
  const love = 'aaaa', set = love.repeat(6), other = 'bbbb'.repeat(6);
  assert.deepEqual(call(''), [[[0, 0]], ['0', '0'], null]);
  assert.deepEqual(call('aab'), [[[0, 0]], ['30', '15'], null]);
  assert.deepEqual(call('aaabbb'), [[[0, 0]], ['40', '40'], 'Golden point']);
  assert.deepEqual(call('aaabbba', { deuce: 'advantage' }), [[[0, 0]], ['AD', '40'], null]);
  assert.deepEqual(call('aaabbbabab', { deuce: 'star' }), [[[0, 0]], ['40', '40'], 'Star point']);
  assert.deepEqual(call('aaaabbbb'.repeat(6) + 'aab'), [[[6, 6]], ['2', '1'], 'Tie-break, first to 7']);
  assert.deepEqual(call(`${set}${other}aab`), [[[6, 0], [0, 6], [2, 1]], null, 'Super tie-break, first to 10']);
  assert.deepEqual(call(set + set), [[[6, 0], [6, 0]], null, null]); // over, not confirmed yet
});

test('a result, and who the later matches wait for', () => {
  const { matches, rounds } = scoreboardOf(base, [
    match({ id: 'k2_0', round: 2, startsAt: at('2027-01-02T07:00:00Z'), a: 't0', b: null, srcA: 'match:k1_0', srcB: 'match:k1_1' }),
    match({ result: { kind: 'played', winner: 'a', sets: [{ a: 6, b: 4 }, { a: 7, b: 6, ta: 7, tb: 2 }] } }),
    match({ id: 'k1_1', index: 1, court: 2, a: 't2', b: null, srcB: 'group:1:1' }),
  ]);
  assert.equal(rounds, 2);
  assert.deepEqual(matches.map((m) => m.title), ['Semi-final 1', 'Semi-final 2', 'Final']);
  assert.deepEqual([matches[0].sets, matches[0].winner, matches[0].result], [[[6, 4], [7, 6]], 0, 'played']);
  assert.deepEqual(matches[1].teams, ['Hina & Zara', 'Runner-up of Group B']);
  assert.deepEqual([matches[2].teams[1], matches[2].known], ['Winner of semi-final 2', [true, false]]);
});

async function get(path, method = 'GET') {
  const asked = [], out = { status: 200, headers: {} };
  const docs = { 'tournaments/on': base, 'tournaments/off': { ...base, webScores: false }, 'tournaments/old': { ...base, webScores: undefined } };
  const db = { doc: (p) => ({
    get: async () => (asked.push(p), { data: () => docs[p] }),
    collection: (c) => ({ get: async () => (asked.push(`${p}/${c}`), { docs: [{ data: () => match() }] }) }),
  }) };
  const res = {
    status(s) { out.status = s; return res; }, set(k, v) { out.headers[k] = v; }, end() {}, json(b) { out.body = b; },
  };
  await serveScoreboard(db, { method, path }, res);
  return { ...out, asked };
}

test('answers only when the organiser turned it on', async () => {
  const on = await get('/api/tournament/on');
  assert.equal(on.body.name, 'Winter Cup');
  assert.match(on.headers['Cache-Control'], /s-maxage/);
  // Off and gone look the same, and the matches aren't even read.
  for (const id of ['off', 'old', 'gone']) {
    const r = await get(`/api/tournament/${id}`);
    assert.deepEqual([r.status, r.body, r.asked], [404, { error: 'off' }, [`tournaments/${id}`]]);
  }
});
test('odd ids and other methods are refused before any read', async () => {
  for (const id of ['', '..', 'a%2Fb', 'x'.repeat(129)]) {
    const r = await get(`/api/tournament/${id}`);
    assert.deepEqual([r.status, r.asked], [400, []], id);
  }
  assert.equal((await get('/api/tournament/on', 'POST')).status, 405);
});

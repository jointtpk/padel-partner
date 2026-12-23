import assert from 'node:assert/strict';
import { test } from 'node:test';
import { makeDraw, schedule, standingsOf } from '../src/draw.js';

const names = (n) => Array.from({ length: n }, (_, i) => `t${i}`);
const settings = { startsOn: '2027-01-02', endsOn: '2027-01-20', dayStart: '18:00', dayEnd: '01:00', matchMinutes: 60, courts: 2 };
const now = new Date('2026-12-23T00:00:00Z');

test('a knockout has one match fewer than teams, for every size', () => {
  for (let n = 2; n <= 32; n++) {
    const { matches } = makeDraw('knockout', names(n));
    assert.equal(matches.length, n - 1);
    const known = matches.flatMap((m) => [m.a, m.b]).filter(Boolean);
    assert.deepEqual([...known].sort(), names(n).sort(), `${n} teams each start once`);
    const feeds = matches.flatMap((m) => [m.srcA, m.srcB]).filter(Boolean);
    assert.equal(new Set(feeds).size, n - 2, 'every match but the final leads somewhere');
    for (const m of matches) {
      assert.ok(Boolean(m.a) !== Boolean(m.srcA) && Boolean(m.b) !== Boolean(m.srcB));
    }
  }
});

test('in a league everyone meets once, and plays once a round', () => {
  for (let n = 2; n <= 12; n++) {
    const { matches } = makeDraw('league', names(n));
    assert.equal(matches.length, (n * (n - 1)) / 2);
    assert.equal(new Set(matches.map((m) => [m.a, m.b].sort().join())).size, matches.length);
    const perRound = matches.flatMap((m) => [`${m.round}${m.a}`, `${m.round}${m.b}`]);
    assert.equal(new Set(perRound).size, perRound.length);
  }
});

test('groups of 3 to 6, winners meet runners-up of another group', () => {
  for (let n = 6; n <= 32; n++) {
    const { groups, matches } = makeDraw('groups', names(n));
    assert.ok(groups.every((g) => g.length >= 3 && g.length <= 6), `${n}`);
    const first = matches.filter((m) => m.stage === 'knockout' && m.round === 1);
    assert.equal(first.length, groups.length);
    for (const m of first) {
      const [, ga, pa] = m.srcA.split(':');
      const [, gb, pb] = m.srcB.split(':');
      assert.notEqual(ga, gb);
      assert.deepEqual([pa, pb], ['0', '1']);
    }
    const half = (g) => first.map((m, i) => ({ i, m })).filter(({ m }) => [m.srcA, m.srcB].some((s) => s.startsWith(`group:${g}:`)))
      .map(({ i }) => i < first.length / 2);
    for (let g = 0; g < groups.length; g++) if (groups.length > 1) assert.notEqual(half(g)[0], half(g)[1]);
    assert.equal(matches.filter((m) => m.stage === 'knockout').length, groups.length * 2 - 1);
  }
});

test('the schedule never double-books a team or court, and keeps the order of play', () => {
  for (const [format, n] of [['knockout', 13], ['league', 7], ['league', 12], ['groups', 6], ['groups', 32]]) {
    for (const courts of [1, 3, 12]) {
      const { matches } = makeDraw(format, names(n));
      assert.equal(schedule(matches, { ...settings, courts }, now), 0, `${format} ${n} ${courts}`);
      const slots = new Set(); const teams = new Set();
      for (const m of matches) {
        const slot = `${m.startsAt.getTime()}/${m.court}`;
        assert.ok(!slots.has(slot)); slots.add(slot);
        for (const t of [m.a, m.b].filter(Boolean)) {
          const key = `${m.startsAt.getTime()}/${t}`;
          assert.ok(!teams.has(key)); teams.add(key);
        }
        for (const src of [m.srcA, m.srcB].filter(Boolean)) {
          const before = src.startsWith('match:')
            ? matches.filter((x) => x.id === src.slice(6)) : matches.filter((x) => x.stage === 'group');
          assert.ok(before.length && before.every((x) => x.startsAt < m.startsAt));
        }
        const hour = (m.startsAt.getUTCHours() + 5) % 24;
        assert.ok(hour >= 18 || hour === 0, 'inside playing hours, Pakistan time');
      }
    }
  }
});

test('says how many matches do not fit', () => {
  const { matches } = makeDraw('league', names(4));
  assert.equal(schedule(matches, { ...settings, endsOn: '2027-01-02', dayEnd: '20:00', courts: 1 }, now), 4);
});

test('standings: wins, then the match between two level teams, then sets and games', () => {
  const scoring = { bestOf: 1, setTo: 6 };
  const m = (a, b, x, y) => ({ a, b, result: { kind: 'played', winner: x > y ? 'a' : 'b', sets: [{ a: x, b: y }] } });
  const order = (matches) => standingsOf(['A', 'B', 'C', 'D'], matches, scoring).map((r) => r.team).join('');
  // A and B both win two; B has the better difference but lost to A.
  assert.equal(order([m('A', 'B', 7, 6), m('A', 'C', 7, 5), m('A', 'D', 0, 6), m('B', 'C', 6, 0), m('B', 'D', 6, 0), m('C', 'D', 6, 0)]), 'ABCD');
  // Three level teams: games decide.
  assert.equal(order([m('A', 'B', 6, 4), m('B', 'C', 6, 0), m('C', 'A', 6, 3), m('A', 'D', 6, 0), m('B', 'D', 6, 0), m('C', 'D', 6, 0)]), 'BACD');
  const walk = standingsOf(['A', 'B'], [{ a: 'A', b: 'B', result: { kind: 'walkover', winner: 'b', sets: [] } }], { bestOf: 3, setTo: 6 });
  assert.deepEqual(walk[0], { team: 'B', played: 1, won: 1, lost: 0, setsFor: 2, setsAgainst: 0, gamesFor: 12, gamesAgainst: 0 });
});

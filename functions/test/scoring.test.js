import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, test } from 'node:test';
import { resultOfSets, scoreOf } from '../src/scoring.js';

// The app runs the same cases, so the two can't drift apart.
const cases = JSON.parse(readFileSync(new URL('../../test/shared/scoring_cases.json', import.meta.url)));

describe('scoring', () => {
  for (const c of cases) {
    test(c.name, () => {
      const s = scoreOf(c.points, c.scoring);
      assert.deepEqual(s.sets, c.sets);
      assert.deepEqual([s.games.a, s.games.b], c.games);
      assert.deepEqual([s.points.a, s.points.b], c.current);
      assert.equal(s.winner, c.winner);
    });
  }
});

test('typed-in scores have to be possible', () => {
  const full = { bestOf: 3, setTo: 6, decider: 'set' };
  const sup = { ...full, decider: 'super' };
  const win = (sets, scoring) => resultOfSets(sets.map(([a, b]) => ({ a, b })), scoring)?.winner ?? null;
  assert.equal(win([[6, 4], [7, 6]], full), 'a');
  assert.equal(win([[6, 4], [5, 7], [3, 6]], full), 'b');
  assert.equal(win([[6, 4], [5, 7], [12, 10]], sup), 'a');
  for (const bad of [[], [[6, 4]], [[6, 5], [6, 0]], [[8, 6], [6, 0]], [[6, 4], [4, 6]],
    [[6, 0], [6, 0], [6, 0]], [[6, 6], [6, 0]], [[-1, 6], [0, 6]], [[6.5, 1], [6, 0]]]) {
    assert.equal(win(bad, full), null, JSON.stringify(bad));
  }
  assert.equal(win([[6, 4], [5, 7], [6, 4]], sup), null);
  assert.equal(resultOfSets([null, null], full), null);
  assert.equal(resultOfSets('66', full), null);
});

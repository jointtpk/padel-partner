// Padel scoring. The app has the same rules in lib/core/models/padel_score.dart,
// and both are tested against test/shared/scoring_cases.json.
//
// A match is kept as the list of who won each point, such as 'aabab', so
// undoing is dropping the last letter and the score can always be worked out.
//
// Rules: FIP Rules of Padel, 2026. `scoring` is
//   bestOf   1 or 3 sets
//   setTo    6, or 4 for mini-sets; a tie-break is played at setTo-all
//   deuce    'advantage', 'golden' (one point decides at deuce) or
//            'star' (one point decides at the third deuce)
//   decider  'set', or 'super' for a tie-break to 10 at one set all

const other = (side) => (side === 'a' ? 'b' : 'a');

function gameWon(p, side, deuce) {
  const mine = p[side]; const lead = mine - p[other(side)];
  if (mine < 4) return false;
  return lead >= 2 || deuce === 'golden' || (deuce === 'star' && mine === 6);
}

/** Points after the match is over are ignored. */
export function scoreOf(points, scoring) {
  const { bestOf, setTo, deuce, decider } = scoring;
  const needed = (bestOf + 1) / 2;
  const sets = [];
  const won = { a: 0, b: 0 };
  let games = { a: 0, b: 0 };
  let p = { a: 0, b: 0 };
  let winner = null;
  const isSuper = () => decider === 'super' && bestOf === 3 && won.a === 1 && won.b === 1;
  const isTieBreak = () => games.a === setTo && games.b === setTo;
  const endSet = (side, set) => {
    sets.push(set);
    games = { a: 0, b: 0 };
    p = { a: 0, b: 0 };
    if (++won[side] === needed) winner = side;
  };

  for (const side of points) {
    if (winner) break;
    p[side]++;
    const lead = p[side] - p[other(side)];
    if (isSuper()) {
      if (p[side] >= 10 && lead >= 2) endSet(side, { a: p.a, b: p.b, super: true });
    } else if (isTieBreak()) {
      if (p[side] >= 7 && lead >= 2) {
        games[side]++;
        endSet(side, { a: games.a, b: games.b, ta: p.a, tb: p.b });
      }
    } else if (gameWon(p, side, deuce)) {
      games[side]++;
      p = { a: 0, b: 0 };
      if (games[side] >= setTo && games[side] - games[other(side)] >= 2) {
        endSet(side, { a: games.a, b: games.b });
      }
    }
  }
  return { sets, games, points: p, winner };
}

/** Who won a set with this final score, or null if it can't end like that. */
export function setWinner({ a, b }, isSuper, setTo) {
  if (!Number.isInteger(a) || !Number.isInteger(b) || a < 0 || b < 0) return null;
  const [high, low] = a > b ? [a, b] : [b, a];
  const ok = isSuper
    ? (high === 10 && low <= 8) || (high > 10 && high < 100 && high - low === 2)
    : (high === setTo && low <= setTo - 2)
      || (high === setTo + 1 && (low === setTo - 1 || low === setTo));
  if (!ok) return null;
  return a > b ? 'a' : 'b';
}

/** The result of a typed-in final score, or null if it isn't a finished match. */
export function resultOfSets(input, { bestOf, setTo, decider }) {
  if (!Array.isArray(input) || input.length > bestOf) return null;
  const needed = (bestOf + 1) / 2;
  const won = { a: 0, b: 0 };
  const sets = [];
  for (const s of input) {
    if (won.a === needed || won.b === needed) return null;
    const isSuper = decider === 'super' && bestOf === 3 && sets.length === 2;
    const side = setWinner(s ?? {}, isSuper, setTo);
    if (!side) return null;
    won[side]++;
    sets.push({ a: s.a, b: s.b, ...(isSuper && { super: true }) });
  }
  const winner = ['a', 'b'].find((x) => won[x] === needed);
  return winner ? { winner, sets } : null;
}

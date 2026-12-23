// The draw, the match schedule and the standings. No database access here.

export const PAKISTAN_OFFSET = 5 * 3600e3;
const MINUTE = 60e3;
const DAY = 86400e3;

export const minutesOf = (hhmm) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3));

const powerOfTwoFor = (n) => 2 ** Math.ceil(Math.log2(n));

/** Seeds in bracket order: 1 and 2 can only meet in the final, and byes go to the top. */
function bracketOrder(size) {
  let order = [0];
  while (order.length < size) {
    const n = order.length * 2;
    order = order.flatMap((s) => [s, n - 1 - s]);
  }
  return order;
}

/**
 * Knockout matches k<round>_<index> for `entrants` in bracket order. Each
 * entrant is { team } or { src }, or null for a bye.
 */
function knockout(entrants) {
  const matches = [];
  let slots = entrants;
  for (let round = 1; slots.length > 1; round++) {
    const next = [];
    for (let i = 0; i < slots.length / 2; i++) {
      const [a, b] = [slots[2 * i], slots[2 * i + 1]];
      if (!a || !b) {
        next.push(a ?? b);
        continue;
      }
      const id = `k${round}_${i}`;
      matches.push({
        id, stage: 'knockout', group: null, round, index: i,
        a: a.team ?? null, b: b.team ?? null, srcA: a.src ?? null, srcB: b.src ?? null,
      });
      next.push({ src: `match:${id}` });
    }
    slots = next;
  }
  return matches;
}

/** Everyone in the group plays everyone once, spread over rounds. */
function roundRobin(teams, group) {
  const ring = teams.length % 2 ? [...teams, null] : [...teams];
  const matches = [];
  for (let round = 1; round < ring.length; round++) {
    let index = 0;
    for (let i = 0; i < ring.length / 2; i++) {
      const [a, b] = [ring[i], ring[ring.length - 1 - i]];
      if (!a || !b) continue;
      matches.push({ id: `g${group}_${round}_${index}`, stage: 'group', group, round, index,
        a, b, srcA: null, srcB: null });
      index++;
    }
    ring.splice(1, 0, ring.pop());
  }
  return matches;
}

export const groupCountFor = (teams) => (teams < 12 ? 2 : teams < 24 ? 4 : 8);

/** `teams` are team ids, already in random order. */
export function makeDraw(format, teams) {
  if (format === 'knockout') {
    const seeds = bracketOrder(powerOfTwoFor(teams.length));
    return {
      groups: [],
      matches: knockout(seeds.map((s) => (s < teams.length ? { team: teams[s] } : null))),
    };
  }
  if (format === 'league') return { groups: [teams], matches: roundRobin(teams, 0) };

  const count = groupCountFor(teams.length);
  const groups = Array.from({ length: count }, (_, g) => teams.filter((_t, i) => i % count === g));
  const place = (g, position) => ({ src: `group:${g}:${position}` });
  // Winners meet runners-up, and two teams from one group only meet again in the final.
  const entrants = [];
  for (let g = 0; g < count; g += 2) entrants.push(place(g, 0), place(g + 1, 1));
  for (let g = 0; g < count; g += 2) entrants.push(place(g + 1, 0), place(g, 1));
  return {
    groups,
    matches: [...groups.flatMap((g, i) => roundRobin(g, i)), ...knockout(entrants)],
  };
}

/** Start times in order. Play may run past midnight. */
function startTimes({ startsOn, endsOn, dayStart, dayEnd, matchMinutes }) {
  const from = minutesOf(dayStart);
  const to = minutesOf(dayEnd) > from ? minutesOf(dayEnd) : minutesOf(dayEnd) + 24 * 60;
  const out = [];
  for (let day = Date.parse(startsOn); day <= Date.parse(endsOn); day += DAY) {
    for (let m = from; m + matchMinutes <= to; m += matchMinutes) {
      out.push(day - PAKISTAN_OFFSET + m * MINUTE);
    }
  }
  return out;
}

/**
 * Gives each match a court and a start time. No team plays twice at once, a
 * match comes after the ones that decide who is in it, and teams get a rest
 * between matches when courts allow. Returns how many matches didn't fit.
 */
export function schedule(matches, settings, now) {
  const times = startTimes(settings).filter((t) => t + settings.matchMinutes * MINUTE > now.getTime());
  const stageOrder = (m) => (m.stage === 'group' ? 0 : 1);
  const waiting = [...matches].sort((x, y) => stageOrder(x) - stageOrder(y) || x.round - y.round);
  const doneBefore = new Set();
  const groupsLeft = () => waiting.some((m) => m.stage === 'group');
  const isReady = (m) => [m.srcA, m.srcB].every((src) => {
    if (!src) return true;
    return src.startsWith('match:') && doneBefore.has(src.slice(6));
  });
  let previous = new Set();
  for (const time of times) {
    if (!waiting.length) break;
    const busy = new Set();
    const placed = [];
    const groupStageOver = !groupsLeft();
    const free = (m) => !busy.has(m.a) && !busy.has(m.b)
      && (isReady(m) || (groupStageOver && (m.srcA ?? '').startsWith('group:')));
    const rested = (m) => !previous.has(m.a) && !previous.has(m.b);
    for (let court = 1; court <= settings.courts; court++) {
      let i = waiting.findIndex((m) => free(m) && rested(m));
      if (i < 0) i = waiting.findIndex(free);
      if (i < 0) break;
      const [m] = waiting.splice(i, 1);
      m.court = court;
      m.startsAt = new Date(time);
      for (const team of [m.a, m.b]) if (team) busy.add(team);
      placed.push(m.id);
    }
    for (const id of placed) doneBefore.add(id);
    previous = busy;
  }
  return waiting.length;
}

/**
 * Orders a group: matches won, then the match between two level teams, then
 * sets and games difference. A walkover counts as winning every set to nil.
 */
export function standingsOf(teams, matches, { bestOf, setTo }) {
  const rows = new Map(teams.map((team) => [team, {
    team, played: 0, won: 0, lost: 0, setsFor: 0, setsAgainst: 0, gamesFor: 0, gamesAgainst: 0,
  }]));
  const beat = new Set();
  for (const m of matches) {
    if (!m.result) continue;
    const { winner, kind } = m.result;
    const sets = kind === 'walkover'
      ? Array.from({ length: (bestOf + 1) / 2 }, () => ({ [winner]: setTo, [winner === 'a' ? 'b' : 'a']: 0 }))
      : m.result.sets;
    beat.add(winner === 'a' ? `${m.a}>${m.b}` : `${m.b}>${m.a}`);
    for (const [me, them] of [['a', 'b'], ['b', 'a']]) {
      const r = rows.get(m[me]);
      r.played++;
      r[winner === me ? 'won' : 'lost']++;
      for (const s of sets) {
        // A set cut short by a team retiring has games but no winner.
        if (!s.unfinished) r[s[me] > s[them] ? 'setsFor' : 'setsAgainst']++;
        // A super tie-break counts as one game, not ten.
        r.gamesFor += s.super ? Number(s[me] > s[them]) : s[me];
        r.gamesAgainst += s.super ? Number(s[them] > s[me]) : s[them];
      }
    }
  }
  const list = [...rows.values()].sort((x, y) => y.won - x.won
    || (y.setsFor - y.setsAgainst) - (x.setsFor - x.setsAgainst)
    || (y.gamesFor - y.gamesAgainst) - (x.gamesFor - x.gamesAgainst));
  for (let i = 0; i + 1 < list.length; i++) {
    const level = list.filter((r) => r.won === list[i].won).length;
    if (level === 2 && list[i].won === list[i + 1].won
      && beat.has(`${list[i + 1].team}>${list[i].team}`)) {
      [list[i], list[i + 1]] = [list[i + 1], list[i]];
    }
  }
  return list;
}

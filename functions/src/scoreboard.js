import { scoreOf } from './scoring.js';
import { isId } from './shared.js';

// The scoreboard on the website, for tournaments whose organiser turned it on
// (`webScores` in tournaments/{id}). Anyone with the address can read it, so it
// has first names only: no accounts, levels, invite code or who was invited.

const iso = (t) => t.toDate().toISOString();
const letter = (group) => String.fromCharCode(65 + group);

/** The first name, as on the app's own scoreboard. */
const firstName = (name) => (name === 'Former player' ? name : name.trim().split(/\s+/)[0]);
const teamName = (team) => team.players.map((p) => firstName(p.name)).join(' & ');

function roundName(round, rounds) {
  return ['Final', 'Semi-final', 'Quarter-final'][rounds - round] ?? `Round of ${2 << (rounds - round)}`;
}

/** The game being played, called the padel way. The app has the same rules in
 *  lib/core/models/padel_score.dart. */
function callOf({ games, points: { a, b }, sets, winner }, { setTo, deuce, decider, bestOf }) {
  if (winner) return { points: null, note: null };
  const plain = { points: [`${a}`, `${b}`] };
  if (decider === 'super' && bestOf === 3 && sets.length === 2) {
    return { ...plain, note: 'Super tie-break, first to 10' };
  }
  if (games.a === setTo && games.b === setTo) return { ...plain, note: 'Tie-break, first to 7' };
  const label = (mine, theirs) =>
    (mine > 3 && mine > theirs ? 'AD' : ['0', '15', '30', '40'][Math.min(mine, 3)]);
  const level = a >= 3 && a === b;
  return {
    points: [label(a, b), label(b, a)],
    note: !level ? null : deuce === 'golden' ? 'Golden point'
      : deuce === 'star' && a === 5 ? 'Star point' : 'Deuce',
  };
}

/** Everything the page shows, worked out here so that the page only lays it out. */
export function scoreboardOf(t, all) {
  const teams = new Map(t.teams.map((team) => [team.id, teamName(team)]));
  const byId = new Map(all.map((m) => [m.id, m]));
  const rounds = Math.max(0, ...all.filter((m) => m.stage === 'knockout').map((m) => m.round));

  const titleOf = (m) => {
    if (m.stage !== 'knockout') return t.format === 'league' ? `Round ${m.round}` : `Group ${letter(m.group)}`;
    const name = roundName(m.round, rounds);
    return m.round === rounds ? name : `${name} ${m.index + 1}`;
  };
  const sideOf = (id, src) => {
    if (id) return teams.get(id) ?? 'Team';
    const [type, first, place] = (src ?? '').split(':');
    if (type === 'match' && byId.has(first)) return `Winner of ${titleOf(byId.get(first)).toLowerCase()}`;
    if (type === 'group') return `${place === '0' ? 'Winner' : 'Runner-up'} of Group ${letter(Number(first))}`;
    return 'To be decided';
  };

  const matches = all.map((m) => {
    const live = m.live && !m.result;
    let sets = m.result?.sets ?? [], call = { points: null, note: null };
    if (live) {
      const s = scoreOf(m.points, t.scoring);
      call = callOf(s, t.scoring);
      const isSuper = call.note?.startsWith('Super');
      sets = s.winner ? s.sets : [...s.sets, isSuper ? s.points : s.games];
      if (isSuper) call.points = null; // it is the last set already
    }
    return {
      title: titleOf(m),
      round: m.stage === 'knockout' ? m.round : null,
      index: m.index,
      court: m.court,
      startsAt: iso(m.startsAt),
      teams: [sideOf(m.a, m.srcA), sideOf(m.b, m.srcB)],
      known: [!!m.a, !!m.b],
      live,
      sets: sets.map((s) => [s.a, s.b]),
      ...call,
      result: m.result?.kind ?? null,
      winner: m.result ? (m.result.winner === 'a' ? 0 : 1) : null,
    };
  }).sort((x, y) => x.startsAt.localeCompare(y.startsAt) || x.court - y.court);

  return {
    name: t.name,
    place: [t.club, t.area].filter(Boolean).join(', '),
    startsOn: t.startsOn,
    endsOn: t.endsOn,
    status: t.status,
    champion: teams.get(t.champion) ?? null,
    teams: [...teams.values()],
    rounds,
    standings: t.standings.map(({ group, rows }) => ({
      title: t.format === 'league' ? 'Table' : `Group ${letter(group)}`,
      through: t.format === 'league' ? 0 : 2,
      rows: rows.map((r) => ({
        team: teams.get(r.team) ?? 'Team',
        played: r.played, won: r.won, lost: r.lost,
        sets: r.setsFor - r.setsAgainst, games: r.gamesFor - r.gamesAgainst,
      })),
    })),
    matches,
  };
}

/** GET /api/tournament/<id>, reached through the website's rewrite. */
export async function serveScoreboard(db, req, res) {
  if (req.method !== 'GET') return void res.status(405).end();
  const id = req.path.split('/').pop();
  if (!isId(id)) return void res.status(400).json({ error: 'invalid' });
  const doc = db.doc(`tournaments/${id}`);
  const t = (await doc.get()).data();
  // Everyone watching shares one answer for this long. Also how long a
  // scoreboard stays up after the organiser turns it off.
  res.set('Cache-Control', 'public, max-age=5, s-maxage=10');
  // The same whether it is off or gone, so as not to say which.
  if (t?.webScores !== true) return void res.status(404).json({ error: 'off' });
  const matches = await doc.collection('matches').get();
  res.json(scoreboardOf(t, matches.docs.map((d) => d.data())));
}

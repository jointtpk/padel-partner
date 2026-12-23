import { isId } from './shared.js';

/** What the public invite page may show. Anyone with the link can read this, so
 *  it names nobody and leaves out the exact address and map pin. */
export function inviteOf(game) {
  const { club, area, court, when, time, duration, level, vibe, price, spots, total } = game;
  return {
    club, area, court, when, time, duration, level, vibe, price, spots, total,
    // 'when' can be "Tomorrow", which only means something next to this date.
    postedAt: game.createdAt?.toDate().toISOString() ?? null,
  };
}

/** GET /api/game/<id>, reached through the website's rewrite. */
export async function serveInvite(db, req, res) {
  if (req.method !== 'GET') return void res.status(405).end();
  const id = req.path.split('/').pop();
  if (!isId(id)) return void res.status(400).json({ error: 'invalid' });
  const game = await db.doc(`games/${id}`).get();
  res.set('Cache-Control', 'public, max-age=30, s-maxage=60');
  if (!game.exists) return void res.status(404).json({ error: 'gone' });
  res.json(inviteOf(game.data()));
}

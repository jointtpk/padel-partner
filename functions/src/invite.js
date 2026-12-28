import { isId } from './shared.js';

// Links to a map, and nothing else a host could type in. The same as in the
// app's share_game_sheet.dart.
const MAP_LINK = /(?:^|\s)(?:https?:\/\/)?((?:maps\.app\.goo\.gl\/|goo\.gl\/maps\/|maps\.apple\.com\/|maps\.google\.com(?:\.pk)?\/|(?:www\.)?google\.com(?:\.pk)?\/maps[/?@])\S+)/i;
const mapLinkOf = (game) => {
  const pasted = MAP_LINK.exec(game.mapLink ?? '');
  return pasted && `https://${pasted[1]}`;
};

/** What the public invite page may show. Anyone with the link can read this, so
 *  it names nobody. The host chooses whether to mark the court on a map. */
export function inviteOf(game) {
  const { club, area, court, when, time, duration, level, vibe, price, spots, total } = game;
  return {
    club, area, court, when, time, duration, level, vibe, price, spots, total,
    mapLink: mapLinkOf(game),
    pin: game.pinLat != null && game.pinLng != null ? { lat: game.pinLat, lng: game.pinLng } : null,
    // Null for games made by older app versions.
    startsAt: game.startsAt ? new Date(game.startsAt).toISOString() : null,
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

import { planOf, rateLimit, text } from './shared.js';

// directory/{uid}   { words, prefixes }, server only. What a player can be found by.
// `ready` on config/directory is set once everyone who had a profile
// before there was a search is in it.

const HOUR = 3600e3;
const MAX_RESULTS = 20;
const MAX_PREFIX = 20;

/** 'Zoë Al-Hassan' → ['zoe', 'al', 'hassan'] */
const wordsIn = (value) => String(value ?? '').normalize('NFKD').toLowerCase()
  .replace(/\p{Mn}/gu, '').split(/[^\p{L}\p{N}\p{Mc}]+/u).filter(Boolean);

export function directoryEntry({ name, handle }) {
  const words = [...new Set([
    ...wordsIn(name), ...wordsIn(handle),
    wordsIn(name).join(''), wordsIn(handle).join(''), // written without the space or dot
  ])].filter(Boolean).slice(0, 20);
  const prefixes = new Set();
  for (const word of words) {
    const letters = [...word].slice(0, MAX_PREFIX);
    for (let i = 1; i <= letters.length; i++) prefixes.add(letters.slice(0, i).join(''));
  }
  return { words, prefixes: [...prefixes] };
}

/** Follows the profile as it is now, because changes can arrive out of order. */
export const indexPlayer = ({ db }, uid) => db.runTransaction(async (tx) => {
  const profile = (await tx.get(db.doc(`users/${uid}`))).data();
  const ref = db.doc(`directory/${uid}`);
  if (profile) tx.set(ref, directoryEntry(profile));
  else tx.delete(ref);
});

async function indexEveryoneOnce(ctx) {
  const done = ctx.db.doc('config/directory');
  if ((await done.get()).data()?.ready) return;
  const uids = (await ctx.db.collection('users').select().get()).docs.map((d) => d.id);
  for (let i = 0; i < uids.length; i += 50) {
    await Promise.all(uids.slice(i, i + 50).map((uid) => indexPlayer(ctx, uid)));
  }
  await done.set({ ready: true });
}

/** Players whose name or username has a word starting with each word typed. */
export async function searchPlayers(ctx, uid, data) {
  const { db, now } = ctx;
  const typed = wordsIn(text(data.query, 100, 'search'))
    .map((w) => [...w].slice(0, MAX_PREFIX).join('')).slice(0, 5);
  if (typed.join('').length < 2) return { players: [] };
  await rateLimit(db, `players:${uid}`, 200, HOUR, now);
  await indexEveryoneOnce(ctx);

  // The longest word leaves the fewest to go through.
  const longest = typed.reduce((a, b) => (b.length > a.length ? b : a));
  const [found, blockedOn] = await Promise.all([
    db.collection('directory').where('prefixes', 'array-contains', longest).limit(500).get(),
    db.collection('devices').where('blocked', 'array-contains', uid).get(),
  ]);
  const hidden = new Set([uid, ...blockedOn.docs.map((d) => d.data().uid)]);
  const whole = (d) => typed.filter((w) => d.data().words.includes(w)).length;
  const uids = found.docs
    .filter((d) => !hidden.has(d.id) && typed.every((w) => d.data().prefixes.includes(w)))
    .sort((a, b) => whole(b) - whole(a))
    .slice(0, MAX_RESULTS).map((d) => d.id);
  if (!uids.length) return { players: [] };

  const read = (path) => db.getAll(...uids.map((id) => db.doc(`${path}/${id}`)));
  const [profiles, entitlements, stats] = await Promise.all(['users', 'entitlements', 'stats'].map(read));
  return {
    players: profiles.flatMap((d, i) => {
      const p = d.data();
      return p ? [{
        uid: d.id, name: p.name, handle: p.handle, level: p.level, tier: p.tier, badge: p.badge,
        avatarColor: p.avatarColor, initials: p.initials, city: p.city,
        games: stats[i].data()?.games ?? 0,
        isPro: planOf(entitlements[i].data(), now) === 'pro',
      }] : [];
    }),
  };
}

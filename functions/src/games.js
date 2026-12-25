import { FieldValue } from 'firebase-admin/firestore';
import {
  fail, FREE_LIMITS, isId, monthKey, planOf, publicSnapshot, text,
} from './shared.js';

const DAY = 86400e3;

const usageRef = (db, uid, now) => db.doc(`users/${uid}/usage/${monthKey(now)}`);

const LIMIT_MESSAGES = {
  host: `Free players can host ${FREE_LIMITS.host} games a month.`,
  join: `Free players can join ${FREE_LIMITS.join} games a month.`,
  chat: `Free players can start ${FREE_LIMITS.chat} new chats a month.`,
};

function enforceLimit(kind, used, plan) {
  if (plan === 'free' && used >= FREE_LIMITS[kind]) {
    fail('resource-exhausted', LIMIT_MESSAGES[kind],
      { reason: 'free_limit', limit: kind, max: FREE_LIMITS[kind] });
  }
}

function number(value, min, max, name) {
  if (typeof value !== 'number' || !(value >= min && value <= max)) {
    fail('invalid-argument', `Invalid ${name}.`);
  }
  return value;
}
const optional = (value, check) => (value == null ? null : check(value));

/** Keeps only known fields. Who is hosting and playing is set here, not by the app. */
export function cleanGame(g, now) {
  if (!g || typeof g !== 'object') fail('invalid-argument', 'Invalid game.');
  if (!isId(g.id)) fail('invalid-argument', 'Invalid game id.');
  const out = { id: g.id };
  for (const f of ['club', 'area', 'when', 'time', 'duration', 'level', 'levelKey',
    'vibe', 'court', 'weather']) out[f] = text(g[f], 200, f);
  const total = number(g.total, 2, 4, 'total');
  return {
    ...out,
    price: number(g.price, 0, 1e7, 'price'),
    total,
    spots: total - 1,
    hostId: 'me',
    playerIds: ['me'],
    playerSnapshots: {},
    hot: false,
    autoApprove: g.autoApprove === true,
    // Milliseconds. Older app versions don't send it, and their games never count.
    ...(g.startsAt != null && {
      startsAt: number(g.startsAt, now.getTime() - 10 * 60e3, now.getTime() + 30 * DAY, 'startsAt'),
    }),
    counted: false,
    totalCost: optional(g.totalCost, (v) => number(v, 0, 1e7, 'totalCost')),
    address: optional(g.address, (v) => text(v, 500, 'address')),
    mapLink: optional(g.mapLink, (v) => text(v, 1000, 'mapLink')),
    pinLat: optional(g.pinLat, (v) => number(v, -90, 90, 'pinLat')),
    pinLng: optional(g.pinLng, (v) => number(v, -180, 180, 'pinLng')),
  };
}

export async function createGame({ db, now }, uid, input) {
  const game = cleanGame(input, now);
  const ref = db.doc(`games/${game.id}`);
  const usage = usageRef(db, uid, now);
  await db.runTransaction(async (tx) => {
    const [existing, profile, entitlement, used, stats] = await tx.getAll(
      ref, db.doc(`users/${uid}`), db.doc(`entitlements/${uid}`), usage, db.doc(`stats/${uid}`));
    if (existing.exists) {
      if (existing.data().hostUid === uid) return; // a retry of the same call
      fail('already-exists', 'That game already exists.');
    }
    const plan = planOf(entitlement.data(), now);
    const hosted = used.data()?.hosted ?? 0;
    enforceLimit('host', hosted, plan);
    tx.create(ref, {
      ...game,
      hostUid: uid,
      hostSnapshot: publicSnapshot(profile.data(), plan, stats.data()),
      createdAt: now,
    });
    tx.set(usage, { hosted: hosted + 1 }, { merge: true });
  });
}

/** Asks to join a game, or joins it at once if the host turned on auto-approve.
 *  Returns the request's status: 'pending' or 'approved'. */
export async function requestToJoin({ db, now }, uid, { gameId, note = '' }) {
  if (!isId(gameId)) fail('invalid-argument', 'Invalid game id.');
  text(note, 1000, 'note');
  const gameRef = db.doc(`games/${gameId}`);
  const requestRef = gameRef.collection('requests').doc(uid);
  const usage = usageRef(db, uid, now);
  return db.runTransaction(async (tx) => {
    const [game, request, profile, entitlement, used, stats] = await tx.getAll(
      gameRef, requestRef, db.doc(`users/${uid}`), db.doc(`entitlements/${uid}`), usage,
      db.doc(`stats/${uid}`));
    if (!game.exists) fail('not-found', 'This game is no longer available.');
    const g = game.data();
    if (g.hostUid === uid || g.playerIds.includes(uid)) {
      fail('failed-precondition', "You're already in this game.");
    }
    if (request.data()?.status === 'pending') return 'pending';
    if (!(g.spots > 0)) fail('failed-precondition', 'This game is full.');
    const joinsNow = g.autoApprove === true;
    if (joinsNow && g.startsAt <= now.getTime()) {
      fail('failed-precondition', 'This game has already started.');
    }

    const plan = planOf(entitlement.data(), now);
    const joins = used.data()?.joins ?? [];
    if (plan === 'free' && !joins.includes(gameId)) {
      // Requests the host declined, or whose game was cancelled, don't count.
      const past = joins.length === 0 ? [] : await tx.getAll(
        ...joins.map((id) => db.doc(`games/${id}/requests/${uid}`)));
      const active = past.filter((d) => ['pending', 'approved'].includes(d.data()?.status));
      enforceLimit('join', active.length, plan);
    }
    const playerSnapshot = publicSnapshot(profile.data(), plan, stats.data());
    const status = joinsNow ? 'approved' : 'pending';
    tx.set(requestRef, { userId: uid, playerSnapshot, note, status, createdAt: now });
    if (joinsNow) {
      tx.update(gameRef, {
        playerIds: [...g.playerIds, uid],
        spots: g.spots - 1,
        playerSnapshots: { ...g.playerSnapshots, [uid]: playerSnapshot },
      });
    }
    if (!joins.includes(gameId)) tx.set(usage, { joins: [...joins, gameId] }, { merge: true });
    return status;
  });
}

/** Opens a direct chat. Replying in a chat someone else opened is never limited. */
export async function startChat({ db, now }, uid, { otherUid }) {
  if (!isId(otherUid) || otherUid === uid) fail('invalid-argument', 'Invalid player.');
  const members = [uid, otherUid].sort();
  const ref = db.doc(`dms/${members.join('__')}`);
  const usage = usageRef(db, uid, now);
  await db.runTransaction(async (tx) => {
    const [thread, other, entitlement, used, friendship] = await tx.getAll(
      ref, db.doc(`users/${otherUid}`), db.doc(`entitlements/${uid}`), usage,
      db.doc(`users/${uid}/friends/${otherUid}`));
    if (!thread.exists && !other.exists) fail('not-found', 'This player is no longer available.');
    // As in firestore.rules. Only the player who was asked can make it so.
    if (friendship.data()?.status !== 'friends') {
      fail('failed-precondition', 'You can only message your friends.');
    }
    if (thread.exists) return;
    const chats = used.data()?.chats ?? 0;
    enforceLimit('chat', chats, planOf(entitlement.data(), now));
    tx.create(ref, { members, startedBy: uid, createdAt: now });
    tx.set(usage, { chats: chats + 1 }, { merge: true });
  });
}

/** When a game is over. The length is text such as "90 min". */
const endOf = (g) =>
  g.startsAt + Math.min(Math.max(parseInt(g.duration, 10) || 90, 30), 240) * 60e3;

/**
 * Adds one played game to the host and each approved player of every game that
 * has ended. Each game counts once, and only if at least two people were in it.
 * A cancelled game is deleted, so it never gets here.
 */
export async function countFinishedGames({ db, now }) {
  const started = await db.collection('games')
    .where('counted', '==', false).where('startsAt', '<=', now.getTime()).get();
  let counted = 0;
  for (const { ref } of started.docs) {
    counted += await db.runTransaction(async (tx) => {
      const g = (await tx.get(ref)).data();
      if (!g || g.counted !== false || endOf(g) > now.getTime()) return 0;
      // The host's app writes the line-up, so check each player was approved
      // after asking to join themselves.
      const joiners = [...new Set(g.playerIds)].filter((id) => id !== 'me' && id !== g.hostUid);
      const requests = joiners.length === 0 ? [] : await tx.getAll(
        ...joiners.map((id) => ref.collection('requests').doc(id)));
      const played = requests.filter((r) => r.data()?.status === 'approved').map((r) => r.id);
      tx.update(ref, { counted: true });
      if (played.length === 0) return 0;
      for (const uid of [g.hostUid, ...played]) {
        tx.set(db.doc(`stats/${uid}`), { games: FieldValue.increment(1) }, { merge: true });
      }
      return 1;
    });
  }
  return counted;
}

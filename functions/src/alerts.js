import { randomUUID } from 'node:crypto';
import { PAKISTAN_OFFSET } from './draw.js';
import { push } from './push.js';
import { monthKey, rateLimit } from './shared.js';

// users/{uid}/alerts/{id}   { kind, title, body, fromUid, gameId, tournamentId, read, createdAt, expiresAt }
// What the bell in the app lists. Creating one also sends it to the player's
// phones (see pushAlert). Chat messages are only pushed, because the inbox
// already lists them.

const DAY = 86400e3;
const HOUR = 3600e3;

const short = (value, max = 150) => {
  const letters = [...String(value ?? '').replace(/\s+/g, ' ').trim()];
  return letters.length > max ? `${letters.slice(0, max - 1).join('')}…` : letters.join('');
};

/** 'Sat, 2 Jan, 5:30 PM' in Pakistan. */
export const whenText = (ms) => {
  const f = (o) => new Intl.DateTimeFormat('en-US', { timeZone: 'UTC', ...o }).format(new Date(ms + PAKISTAN_OFFSET));
  return `${f({ weekday: 'short' })}, ${f({ day: 'numeric' })} ${f({ month: 'short' })}, `
    + f({ hour: 'numeric', minute: '2-digit' }).replace(/\s/g, ' ');
};
const startText = (g) => (g.startsAt ? whenText(g.startsAt) : `${g.when}, ${g.time}`);

/** From the saved profile, because the copies on games are written by the host's app. */
const nameOf = async (db, uid) => short((await db.doc(`users/${uid}`).get()).data()?.name, 40) || 'A player';

/**
 * Adds an alert for each of `uids`. The same `id` is only ever added once.
 *
 * Both profiles are read in the transaction that adds it, because either player
 * may be deleting their account right now. Deleting removes the profile first
 * and the alerts after it, so an alert is either not added or cleaned up.
 */
export async function alert({ db, now }, uids, alertOf, id = randomUUID()) {
  const from = alertOf.fromUid ?? null;
  const to = [...new Set(uids)].filter((uid) => uid && uid !== from);
  await Promise.all(to.map((uid) => db.runTransaction(async (tx) => {
    const player = db.doc(`users/${uid}`);
    const ref = player.collection('alerts').doc(id);
    const [profile, old, sender] = await tx.getAll(player, ref, ...(from ? [db.doc(`users/${from}`)] : []));
    if (!profile.exists || old.exists) return;
    const senderGone = sender?.exists === false;
    // Players still need to know that a game is off when its host has left.
    if (senderGone && alertOf.kind !== 'gameCancelled') return;
    tx.create(ref, {
      kind: alertOf.kind,
      title: short(alertOf.title, 80),
      body: short(alertOf.body),
      fromUid: senderGone ? null : from,
      gameId: alertOf.gameId ?? null,
      tournamentId: alertOf.tournamentId ?? null,
      read: false,
      createdAt: now,
      expiresAt: new Date(now.getTime() + 30 * DAY),
    });
  })));
}

/** For what has already happened: a failed alert must not make it look undone. */
export const tell = (ctx, uids, alertOf) => alert(ctx, uids, alertOf)
  .catch((e) => console.error('Alert failed:', e));

const CHANNELS = { friendRequest: 'friends', friendAccepted: 'friends', gameHosted: 'friends' };

/** News that replaces older news on the phone's screen instead of adding to it:
 *  an invite to a game a friend hosts, and the latest change to a game. */
const TAGS = { gameHosted: 'game', gameInvite: 'game', gameChanged: 'changed' };

/** An alert was added: show it on the player's phones. */
export const pushAlert = (ctx, uid, id, a) => push(ctx, [uid], {
  title: a.title,
  body: a.body,
  fromUid: a.fromUid,
  tag: TAGS[a.kind] ? `${TAGS[a.kind]}_${a.gameId}` : id,
  channel: CHANNELS[a.kind] ?? (a.tournamentId ? 'tournaments' : 'games'),
  ttlMs: a.kind === 'gameReminder' ? HOUR : undefined,
  data: { kind: a.kind, alertId: id, fromUid: a.fromUid, gameId: a.gameId, tournamentId: a.tournamentId },
});

/** Whether this may alert once more. For what someone could repeat as often as they like. */
async function allowed({ db, now }, key, max) {
  try {
    await rateLimit(db, key, max, DAY, now);
    return true;
  } catch (e) {
    if (e.code === 'resource-exhausted') return false;
    throw e;
  }
}

// ─── Games ─────────────────────────────────────────────────────────────────

/** Who asked to join themselves, or is a friend the host invited. The host's app writes `playerIds`, so without
 *  this check a host could send notifications to anyone. */
async function joinersOf(db, gameId, statuses) {
  const docs = (await db.collection(`games/${gameId}/requests`).where('status', 'in', statuses).get()).docs;
  return docs.map((d) => d.id);
}

export async function gameMessage(ctx, gameId, messageId, m) {
  const { db } = ctx;
  const g = (await db.doc(`games/${gameId}`).get()).data();
  if (!g) return;
  const approved = await joinersOf(db, gameId, ['approved']);
  const uids = [g.hostUid, ...approved.filter((uid) => g.playerIds.includes(uid))]
    .filter((uid) => uid !== m.fromUid);
  if (!uids.length) return;
  await push(ctx, uids, {
    title: short(g.club, 80) || 'Game chat',
    body: `${await nameOf(db, m.fromUid)}: ${short(m.text)}`,
    fromUid: m.fromUid,
    tag: messageId,
    thread: gameId,
    channel: 'messages',
    data: { kind: 'gameMessage', gameId, fromUid: m.fromUid },
  });
}

export async function tournamentMessage(ctx, tournamentId, messageId, m) {
  const t = (await ctx.db.doc(`tournaments/${tournamentId}`).get()).data();
  if (!t) return;
  const uids = [t.organiserUid, ...t.teams.flatMap((team) => team.players.map((p) => p.uid))]
    .filter((uid) => uid && uid !== m.fromUid);
  if (!uids.length) return;
  await push(ctx, uids, {
    title: short(t.name, 80),
    body: `${await nameOf(ctx.db, m.fromUid)}: ${short(m.text)}`,
    fromUid: m.fromUid,
    tag: messageId,
    thread: tournamentId,
    channel: 'messages',
    data: { kind: 'tournamentMessage', tournamentId, fromUid: m.fromUid },
  });
}

export async function directMessage(ctx, conversationId, messageId, m) {
  const uids = conversationId.split('__').filter((uid) => uid !== m.fromUid);
  await push(ctx, uids, {
    title: await nameOf(ctx.db, m.fromUid),
    body: short(m.text),
    fromUid: m.fromUid,
    tag: messageId,
    thread: conversationId,
    channel: 'messages',
    data: { kind: 'directMessage', fromUid: m.fromUid },
  });
}

export async function requestChanged(ctx, { gameId, uid, eventId }, before, after) {
  if (!after) {
    // Only cancelling the game deletes a request that waits for an answer.
    // Players who were in are told by gameChanged.
    if (before.status !== 'pending' || !isAhead(before, ctx.now)) return;
    await alert(ctx, [uid], {
      kind: 'gameCancelled', title: 'Game cancelled', body: `${before.club}, which you asked to join`, fromUid: before.hostUid,
    }, eventId);
    return;
  }
  if (after.status === before?.status) return;
  const g = (await ctx.db.doc(`games/${gameId}`).get()).data();
  if (!g) return;
  const about = { gameId, body: `${g.club}, ${startText(g)}` };
  const send = (to, a) => alert(ctx, [to], { ...about, ...a }, eventId);
  if (after.status === 'pending') {
    await send(g.hostUid, { kind: 'joinRequest', title: `${await nameOf(ctx.db, uid)} wants to join`, fromUid: uid });
  } else if (after.status === 'approved' && before?.status === 'pending') {
    await send(uid, { kind: 'joinApproved', title: "You're in!", fromUid: g.hostUid });
  } else if (after.status === 'invited') {
    // The invite says it all, so it takes the place of "is hosting a game".
    await ctx.db.doc(`users/${uid}/alerts/${hostedId(gameId)}`).delete();
    await send(uid, { kind: 'gameInvite', title: `${await nameOf(ctx.db, g.hostUid)} invited you to play`, fromUid: g.hostUid });
  } else if (after.status === 'declined' && before?.status === 'invited') {
    await send(g.hostUid, { kind: 'inviteDeclined', title: `${await nameOf(ctx.db, uid)} can't play`, fromUid: uid });
  } else if (after.status === 'approved') { // auto-approve, or accepted the invite
    await send(g.hostUid, { kind: 'playerJoined', title: `${await nameOf(ctx.db, uid)} joined your game`, fromUid: uid });
  } else if (after.status === 'declined') {
    await send(uid, { kind: 'joinDeclined', title: "The host couldn't fit you in", fromUid: g.hostUid });
  }
}

const isAhead = (g, now) => g.startsAt > now.getTime(); // false without a start time

const hostedId = (gameId) => `hosted_${gameId}`;

/** Checked on both sides, because each player can only accept on their own. */
async function friendsOf(db, uid) {
  const mine = (await db.collection(`users/${uid}/friends`).where('status', '==', 'friends').get()).docs;
  if (!mine.length) return [];
  const theirs = await db.getAll(...mine.map((d) => db.doc(`users/${d.id}/friends/${uid}`)));
  return mine.map((d) => d.id).filter((_, i) => theirs[i].data()?.status === 'friends');
}

/** Tells the host's friends about a new game: at most 3 games a day from one
 *  host, and 5 a day to one player. */
async function gameHosted(ctx, gameId, g) {
  const { db } = ctx;
  const friends = await friendsOf(db, g.hostUid);
  if (!friends.length || !(await allowed(ctx, `hostedAlerts:from:${g.hostUid}`, 3))) return;
  const involved = await joinersOf(db, gameId, ['pending', 'approved', 'invited']);
  const to = await Promise.all(friends.filter((uid) => !involved.includes(uid))
    .map(async (uid) => ((await allowed(ctx, `hostedAlerts:to:${uid}`, 5)) ? uid : null)));
  await alert(ctx, to, {
    kind: 'gameHosted',
    title: `${await nameOf(db, g.hostUid)} is hosting a game`,
    body: `${g.club}, ${startText(g)}`,
    gameId,
    fromUid: g.hostUid,
  }, hostedId(gameId));
}

export async function gameChanged(ctx, { gameId, eventId }, before, after) {
  const { db, now } = ctx;
  if (!isAhead(before ?? after, now)) return;
  if (!before) {
    await gameHosted(ctx, gameId, after);
    return;
  }
  if (!after) {
    const friends = await friendsOf(db, before.hostUid);
    await Promise.all(friends.map((uid) => db.doc(`users/${uid}/alerts/${hostedId(gameId)}`).delete()));
    // The app deletes the requests first, so check what the server recorded
    // when each player asked to join. Games are at most 30 days ahead.
    const months = [monthKey(now), monthKey(new Date(now.getTime() - 31 * DAY))];
    const joined = await Promise.all(before.playerIds
      .filter((uid) => uid !== 'me' && uid !== before.hostUid)
      .map(async (uid) => {
        const usage = await db.getAll(...months.map((m) => db.doc(`users/${uid}/usage/${m}`)));
        return usage.some((u) => u.data()?.joins?.includes(gameId)) ? uid : null;
      }));
    await alert(ctx, joined, {
      kind: 'gameCancelled', title: 'Game cancelled', body: `${before.club}, ${startText(before)}`, fromUid: before.hostUid,
    }, eventId);
    return;
  }
  const moved = ['when', 'time', 'startsAt', 'duration'].some((f) => before[f] !== after[f]);
  const elsewhere = ['club', 'area', 'court', 'address'].some((f) => (before[f] ?? null) !== (after[f] ?? null));
  if (!moved && !elsewhere) return;
  await alert(ctx, await joinersOf(db, gameId, ['pending', 'approved', 'invited']), {
    kind: 'gameChanged',
    title: moved ? 'New time for your game' : 'Your game has moved',
    body: `${after.club}, ${after.court}, ${startText(after)}`,
    gameId,
    fromUid: after.hostUid,
  }, eventId);
}

/** Tells everyone in a game that it starts within the hour, once. */
export async function remindPlayers(ctx) {
  const { db, now } = ctx;
  const soon = await db.collection('games')
    .where('startsAt', '>', now.getTime()).where('startsAt', '<=', now.getTime() + HOUR).get();
  for (const d of soon.docs) {
    const g = d.data();
    const joined = (await joinersOf(db, d.id, ['approved'])).filter((uid) => g.playerIds.includes(uid));
    if (!joined.length) continue;
    await alert(ctx, [g.hostUid, ...joined], {
      kind: 'gameReminder',
      title: `Your game starts at ${whenText(g.startsAt).split(', ').at(-1)}`,
      body: `${g.club}, ${g.court}`,
      gameId: d.id,
    }, `reminder_${d.id}_${g.startsAt}`);
  }
}

// ─── Friends ───────────────────────────────────────────────────────────────

export async function friendChanged(ctx, { uid, otherUid, eventId }, before, after) {
  if (!after || after.status === before?.status) return;
  const asked = after.status === 'pending_in';
  if (!asked && !(after.status === 'friends' && before?.status === 'pending_out')) return;
  if (asked) {
    // Asking can be undone and repeated as often as someone likes.
    if (!(await allowed(ctx, `friendAlert:${otherUid}:${uid}`, 3))
      || !(await allowed(ctx, `friendAlerts:${otherUid}`, 50))) return;
  }
  const name = await nameOf(ctx.db, otherUid);
  await alert(ctx, [uid], {
    kind: asked ? 'friendRequest' : 'friendAccepted',
    title: asked ? 'New friend request' : 'Friend request accepted',
    body: asked ? `${name} wants to be friends` : `You and ${name} are now friends`,
    fromUid: otherUid,
  }, eventId);
}

// Security regression tests for firestore.rules. Run with `npm test`.
// RULES_FILE=<path> runs the same suite against another version of the rules.
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc, arrayUnion, Bytes, collection, collectionGroup, deleteDoc, deleteField, doc, getDoc,
  getDocs, increment, orderBy, query, serverTimestamp, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const rulesFile = process.env.RULES_FILE ?? '../../firestore.rules';
const HOST = 'host-1';
const JOINER = 'joiner-2';
const OTHER = 'other-3';
const PRO = 'pro-4';
const DM = `${HOST}__${JOINER}`;

let env;
let host; let joiner; let other; let pro; // signed in with an emailed code
let anon; // anonymous sign-in, as old app versions and attackers can get
let guest; // not signed in

const now = () => serverTimestamp();
const player = { id: 'me', name: 'Test', handle: '@test', level: 1.5, isPro: false };
const proPlayer = { ...player, isPro: true };
const profile = (over = {}) => ({
  id: 'me', name: 'Test', handle: '@test', level: 1.5, tier: 'rookie', badge: 'Rookie',
  avatarColor: 0xffd5c7ff, initials: 'TE', city: 'Karachi', wins: 0, games: 0,
  age: 30, gender: 'M', bio: null, tags: {}, ...over,
});
const game = (over = {}) => ({
  id: 'g_1', club: 'Club', area: 'DHA', when: 'Today', time: '7:00 PM',
  duration: '90 min', level: 'Regular', levelKey: 'regular', price: 1200,
  spots: 2, total: 4, hostId: 'me', playerIds: ['me', JOINER], vibe: 'Chill',
  court: 'Court 1', weather: 'Indoor', hot: false, totalCost: 4800,
  address: null, pinLat: null, pinLng: null, mapLink: null, autoApprove: false,
  hostSnapshot: player, playerSnapshots: { [JOINER]: player }, hostUid: HOST,
  createdAt: now(), ...over,
});
const joinRequest = (over = {}) => ({
  userId: OTHER, playerSnapshot: player, note: '', status: 'pending', createdAt: now(), ...over,
});
const message = (fromUid, over = {}) => ({
  fromUid, text: 'hi', t: '7:00 PM', createdAt: now(), ...over,
});
const report = (over = {}) => ({
  reporterUid: HOST, reportedUid: JOINER, reason: 'Spam or fake profile',
  content: null, createdAt: now(), ...over,
});
const entry = (status, otherUid, over = {}) => ({
  status, otherUid, otherSnapshot: player, updatedAt: now(), ...over,
});

const as = (uid, provider = 'custom') =>
  env.authenticatedContext(uid, { firebase: { sign_in_provider: provider } }).firestore();
/** Writes past the rules, as the server does. */
const seed = (path, data) => env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));

/** The joiner asked the host in the data below; this is the host's yes. */
const befriend = async () => {
  await seed(`users/${HOST}/friends/${JOINER}`, entry('friends', JOINER));
  await seed(`users/${JOINER}/friends/${HOST}`, entry('friends', HOST));
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-padel-partner',
    firestore: { rules: readFileSync(new URL(rulesFile, import.meta.url), 'utf8') },
  });
  [host, joiner, other, pro] = [HOST, JOINER, OTHER, PRO].map((u) => as(u));
  anon = as(HOST, 'anonymous'); // even with the right uid
  guest = env.unauthenticatedContext().firestore();
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    await setDoc(doc(d, 'games/g_1'), game());
    await setDoc(doc(d, 'games/g_pro'), game({ id: 'g_pro', hostUid: PRO }));
    await setDoc(doc(d, `games/g_1/requests/${OTHER}`), joinRequest());
    await setDoc(doc(d, 'games/g_1/messages/m1'), message(HOST));
    await setDoc(doc(d, `dms/${DM}`), { members: [HOST, JOINER], startedBy: HOST });
    await setDoc(doc(d, `dms/${DM}/messages/m1`), message(HOST));
    await setDoc(doc(d, `users/${HOST}`), profile());
    await setDoc(doc(d, `users/${HOST}/usage/2026-12`), { hosted: 2 });
    await setDoc(doc(d, `users/${HOST}/friends/${JOINER}`), entry('pending_in', JOINER));
    await setDoc(doc(d, `users/${JOINER}/friends/${HOST}`), entry('pending_out', HOST));
    await setDoc(doc(d, `entitlements/${HOST}`), { trialEndsAt: new Date(Date.now() + 1e9) });
    await setDoc(doc(d, `entitlements/${JOINER}`), { proExpiresAt: new Date(Date.now() - 1e6) });
    await setDoc(doc(d, `entitlements/${PRO}`), { proExpiresAt: new Date(Date.now() + 1e9) });
    await setDoc(doc(d, 'accounts/a'), { uid: HOST, email: 'a@b.co' });
    await setDoc(doc(d, 'signInCodes/a'), { codeHash: 'x' });
    await setDoc(doc(d, 'purchases/p'), { uid: PRO });
    await setDoc(doc(d, 'trials/a'), {});
    await setDoc(doc(d, 'rateLimits/a'), {});
  });
});

describe('app flows keep working', () => {
  test('browse, edit and cancel my game', async () => {
    await assertSucceeds(getDocs(query(collection(other, 'games'), orderBy('createdAt', 'desc'))));
    await assertSucceeds(updateDoc(doc(host, 'games/g_1'), { club: 'New club', mapLink: 'https://maps.google.com' }));
    await assertSucceeds(deleteDoc(doc(host, 'games/g_1')));
  });
  test('only the host arranges the line-up, and everyone in the app sees it', async () => {
    const positions = { me: 1, [JOINER]: 0 };
    await assertSucceeds(updateDoc(doc(host, 'games/g_1'), { positions }));
    const seen = await assertSucceeds(getDoc(doc(other, 'games/g_1')));
    assert.deepEqual(seen.data().positions, positions);
    for (const db of [joiner, other, anon, guest]) {
      await assertFails(updateDoc(doc(db, 'games/g_1'), { positions: { me: 2 } }));
    }
    for (const bad of ['x', { me: 4 }, { me: 'x' }, { me: 0, a: 1, b: 2, c: 3, d: 3 }]) {
      await assertFails(updateDoc(doc(host, 'games/g_1'), { positions: bad }));
    }
    // Other changes still go through once a line-up is saved.
    await assertSucceeds(updateDoc(doc(host, 'games/g_1'), { club: 'New club' }));
  });
  test('sharing by link: a player who is not the host opens the game by its id, but cannot publish over it', async () => {
    const shared = await assertSucceeds(getDoc(doc(other, 'games/g_1')));
    await assertFails(setDoc(doc(other, 'games/g_1'), { ...shared.data(), hostUid: OTHER }));
    await assertFails(setDoc(doc(other, 'games/g_shared'), { ...shared.data(), id: 'g_shared', hostUid: OTHER }));
    await assertSucceeds(getDoc(doc(other, 'games/g_missing')));
  });
  test('host reviews and approves a request in one step', async () => {
    await assertSucceeds(getDocs(query(collection(host, 'games/g_1/requests'), where('status', '==', 'pending'))));
    const b = writeBatch(host);
    b.update(doc(host, 'games/g_1'), {
      playerIds: arrayUnion(OTHER), spots: increment(-1), [`playerSnapshots.${OTHER}`]: player, hostSnapshot: player,
    });
    b.update(doc(host, `games/g_1/requests/${OTHER}`), { status: 'approved' });
    await assertSucceeds(b.commit());
    await assertSucceeds(getDoc(doc(other, `games/g_1/requests/${OTHER}`)));
  });
  test('watching my own request before it exists', () =>
    assertSucceeds(getDoc(doc(joiner, `games/g_1/requests/${JOINER}`))));
  test('game chat between players, direct messages between two friends', async () => {
    await befriend();
    for (const [db, uid] of [[host, HOST], [joiner, JOINER]]) {
      for (const path of ['games/g_1/messages', `dms/${DM}/messages`]) {
        await assertSucceeds(addDoc(collection(db, path), message(uid)));
        await assertSucceeds(getDocs(query(collection(db, path), orderBy('createdAt'))));
      }
    }
  });
  test('friend request, accept and remove', async () => {
    let b = writeBatch(host);
    b.set(doc(host, `users/${HOST}/friends/${OTHER}`), entry('pending_out', OTHER, { otherSnapshot: null }));
    b.set(doc(host, `users/${OTHER}/friends/${HOST}`), entry('pending_in', HOST));
    await assertSucceeds(b.commit());
    b = writeBatch(other);
    b.set(doc(other, `users/${OTHER}/friends/${HOST}`), { status: 'friends', otherUid: HOST, updatedAt: now() }, { merge: true });
    b.set(doc(other, `users/${HOST}/friends/${OTHER}`), entry('friends', OTHER), { merge: true });
    await assertSucceeds(b.commit());
    b = writeBatch(host);
    b.delete(doc(host, `users/${HOST}/friends/${OTHER}`));
    b.delete(doc(host, `users/${OTHER}/friends/${HOST}`));
    await assertSucceeds(b.commit());
  });
  test('cancel or decline a friend request, and update my profile at a friend', async () => {
    for (const [db, uid, otherUid] of [[joiner, JOINER, HOST], [host, HOST, JOINER]]) {
      await seed(`users/${HOST}/friends/${JOINER}`, entry('pending_in', JOINER));
      await seed(`users/${JOINER}/friends/${HOST}`, entry('pending_out', HOST));
      await assertSucceeds(updateDoc(doc(db, `users/${otherUid}/friends/${uid}`),
        { otherSnapshot: { ...player, name: 'New name' }, updatedAt: now() }));
      const b = writeBatch(db);
      b.delete(doc(db, `users/${uid}/friends/${otherUid}`));
      b.delete(doc(db, `users/${otherUid}/friends/${uid}`));
      await assertSucceeds(b.commit());
      // Never brings back a friendship that has ended.
      await assertFails(updateDoc(doc(db, `users/${otherUid}/friends/${uid}`),
        { otherSnapshot: player, updatedAt: now() }));
    }
  });
  test('two players asking each other: the second is refused, and can accept instead', async () => {
    let b = writeBatch(host);
    b.set(doc(host, `users/${HOST}/friends/${JOINER}`), entry('pending_out', JOINER));
    b.set(doc(host, `users/${JOINER}/friends/${HOST}`), entry('pending_in', HOST));
    await assertFails(b.commit());
    b = writeBatch(host);
    b.set(doc(host, `users/${HOST}/friends/${JOINER}`), { status: 'friends', otherUid: JOINER, updatedAt: now() }, { merge: true });
    b.set(doc(host, `users/${JOINER}/friends/${HOST}`), entry('friends', HOST), { merge: true });
    await assertSucceeds(b.commit());
  });
  test('save and read my profile, my plan and my usage', async () => {
    await assertSucceeds(setDoc(doc(host, `users/${HOST}`), profile({ name: 'New' })));
    await assertSucceeds(getDoc(doc(host, `users/${HOST}`)));
    await assertSucceeds(getDoc(doc(host, `entitlements/${HOST}`)));
    await assertSucceeds(getDoc(doc(host, `users/${HOST}/usage/2026-12`)));
  });
  test('a paying player can show the gold tick', () =>
    assertSucceeds(updateDoc(doc(pro, 'games/g_pro'), { hostSnapshot: proPlayer })));
  test('report a user, with and without a message', async () => {
    await assertSucceeds(addDoc(collection(host, 'reports'), report()));
    await assertSucceeds(addDoc(collection(host, 'reports'), report({ content: 'bad message' })));
  });
});

describe('attacks are rejected', () => {
  test('callers without a verified email get nothing', async () => {
    for (const db of [guest, anon]) {
      await assertFails(getDocs(collection(db, 'games')));
      await assertFails(getDocs(collection(db, `dms/${DM}/messages`)));
      await assertFails(getDoc(doc(db, `users/${HOST}`)));
      await assertFails(updateDoc(doc(db, 'games/g_1'), { club: 'x' }));
      await assertFails(deleteDoc(doc(db, 'games/g_1')));
      await assertFails(addDoc(collection(db, `dms/${DM}/messages`), message(HOST)));
    }
  });
  test('a stranger reads a private chat', async () => {
    await assertFails(getDocs(collection(other, `dms/${DM}/messages`)));
    await assertFails(getDoc(doc(other, `dms/${DM}/messages/m1`)));
    await assertFails(getDocs(collection(other, 'games/g_1/messages')));
    await assertFails(getDocs(collectionGroup(other, 'messages')));
    await assertFails(getDocs(query(collectionGroup(other, 'messages'), where('fromUid', '==', HOST))));
  });
  test('sending a message as someone else, or into a chat I am not in', async () => {
    await assertFails(addDoc(collection(joiner, `dms/${DM}/messages`), message(HOST)));
    await assertFails(addDoc(collection(joiner, 'games/g_1/messages'), message(HOST)));
    await assertFails(addDoc(collection(other, `dms/${DM}/messages`), message(OTHER)));
    await assertFails(addDoc(collection(other, 'games/g_1/messages'), message(OTHER)));
  });
  test('messaging someone who is not a friend, or no longer one', async () => {
    const send = (db, uid) => addDoc(collection(db, `dms/${DM}/messages`), message(uid));
    const bothFail = async () => {
      await assertFails(send(host, HOST));
      await assertFails(send(joiner, JOINER));
    };
    await bothFail(); // only asked
    await befriend();
    await assertSucceeds(send(joiner, JOINER));
    const b = writeBatch(host);
    b.delete(doc(host, `users/${HOST}/friends/${JOINER}`));
    b.delete(doc(host, `users/${JOINER}/friends/${HOST}`));
    await b.commit();
    await bothFail();
    await assertSucceeds(getDocs(collection(host, `dms/${DM}/messages`))); // still readable
  });
  test('rewriting or deleting a sent message', async () => {
    for (const db of [host, joiner]) {
      await assertFails(updateDoc(doc(db, `dms/${DM}/messages/m1`), { text: 'forged' }));
      await assertFails(updateDoc(doc(db, 'games/g_1/messages/m1'), { text: 'forged' }));
      await assertFails(deleteDoc(doc(db, `dms/${DM}/messages/m1`)));
    }
    await assertFails(deleteDoc(doc(joiner, 'games/g_1/messages/m1')));
  });
  test('oversized, backdated or padded messages', async () => {
    const c = collection(host, 'games/g_1/messages');
    await assertFails(addDoc(c, message(HOST, { text: 'x'.repeat(4001) })));
    await assertFails(addDoc(c, message(HOST, { createdAt: new Date(0) })));
    await assertFails(addDoc(c, message(HOST, { extra: 'x' })));
  });
  test("changing or deleting someone else's game", async () => {
    for (const db of [joiner, other]) {
      await assertFails(updateDoc(doc(db, 'games/g_1'), { club: 'Hacked' }));
      await assertFails(updateDoc(doc(db, 'games/g_1'), { playerIds: ['me', OTHER] }));
      await assertFails(deleteDoc(doc(db, 'games/g_1')));
    }
  });
  test('handing over, backdating or malforming my own game', async () => {
    const ref = doc(host, 'games/g_1');
    await assertFails(updateDoc(ref, { hostUid: OTHER }));
    await assertFails(updateDoc(ref, { hostUid: deleteField() }));
    await assertFails(updateDoc(ref, { createdAt: now() }));
    await assertFails(updateDoc(ref, { club: 'x'.repeat(201) }));
    await assertFails(updateDoc(ref, { playerIds: Array(5).fill('u') }));
    await assertFails(updateDoc(ref, { extra: 1 }));
    await assertFails(updateDoc(ref, { hostSnapshot: { ...player, email: 'a@b.co' } }));
  });
  test('skipping the free limits by writing directly', async () => {
    await assertFails(setDoc(doc(host, 'games/g_9'), game({ id: 'g_9' })));
    await assertFails(setDoc(doc(joiner, 'games/g_pro/requests/joiner-2'), joinRequest({ userId: JOINER })));
    await assertFails(setDoc(doc(host, `dms/${HOST}__${OTHER}`), { members: [HOST, OTHER] }));
    await assertFails(addDoc(collection(host, `dms/${HOST}__${OTHER}/messages`), message(HOST)));
    await assertFails(setDoc(doc(host, `users/${HOST}/usage/2026-12`), { hosted: 0 }));
    await assertFails(deleteDoc(doc(host, `users/${HOST}/usage/2026-12`)));
  });
  test('a player approves or withdraws their own request', async () => {
    const ref = doc(other, `games/g_1/requests/${OTHER}`);
    await assertFails(updateDoc(ref, { status: 'approved' }));
    await assertFails(deleteDoc(ref));
  });
  test('the host sees who is invited, but cannot answer for them', async () => {
    await env.withSecurityRulesDisabled((c) => setDoc(
      doc(c.firestore(), `games/g_1/requests/${OTHER}`), { userId: OTHER, status: 'invited', slot: 2 }));
    const ref = doc(host, `games/g_1/requests/${OTHER}`);
    await assertSucceeds(getDoc(ref));
    await assertFails(updateDoc(ref, { status: 'approved' }));
    await assertFails(updateDoc(ref, { status: 'pending' }));
  });
  test('reading or deciding requests for a game I do not host', async () => {
    await assertFails(getDocs(collection(joiner, 'games/g_1/requests')));
    await assertFails(getDoc(doc(joiner, `games/g_1/requests/${OTHER}`)));
    await assertFails(updateDoc(doc(joiner, `games/g_1/requests/${OTHER}`), { status: 'declined' }));
  });
  test('a host rewrites a request beyond its decision', async () => {
    const ref = doc(host, `games/g_1/requests/${OTHER}`);
    await assertFails(updateDoc(ref, { status: 'approved', userId: JOINER }));
    await assertFails(updateDoc(ref, { status: 'maybe' }));
  });
  test('giving myself Pro, a longer trial or a gold tick', async () => {
    for (const db of [host, joiner]) {
      const uid = db === host ? HOST : JOINER;
      await assertFails(setDoc(doc(db, `entitlements/${uid}`), { proExpiresAt: new Date(2100, 1) }));
      await assertFails(updateDoc(doc(db, `entitlements/${uid}`), { trialEndsAt: new Date(2100, 1) }));
    }
    await assertFails(setDoc(doc(host, `users/${HOST}`), profile({ isPro: true })));
    await assertFails(updateDoc(doc(host, 'games/g_1'), { hostSnapshot: proPlayer })); // on trial
    await assertFails(setDoc(doc(joiner, `users/${OTHER}/friends/${JOINER}`), // Pro has expired
      entry('pending_in', JOINER, { otherSnapshot: proPlayer })));
  });
  test("reading or changing someone else's profile, plan or friends", async () => {
    await assertFails(getDoc(doc(other, `users/${HOST}`)));
    await assertFails(getDocs(collection(other, 'users')));
    await assertFails(setDoc(doc(other, `users/${HOST}`), profile()));
    await assertFails(getDoc(doc(other, `entitlements/${HOST}`)));
    await assertFails(getDocs(collection(other, `users/${HOST}/friends`)));
    await assertFails(deleteDoc(doc(other, `users/${HOST}/friends/${JOINER}`)));
  });
  test('becoming friends without being accepted', async () => {
    // The joiner asked the host, so only the host can say yes.
    await assertFails(updateDoc(doc(joiner, `users/${HOST}/friends/${JOINER}`), { status: 'friends', updatedAt: now() }));
    await assertFails(updateDoc(doc(joiner, `users/${JOINER}/friends/${HOST}`), { status: 'friends', updatedAt: now() }));
    await assertFails(setDoc(doc(other, `users/${HOST}/friends/${OTHER}`), entry('friends', OTHER)));
    await assertFails(setDoc(doc(other, `users/${HOST}/friends/${PRO}`), entry('pending_in', PRO)));
  });
  test('raising my own count of games played, or counting a game early', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), `stats/${HOST}`), { games: 2 });
      await setDoc(doc(ctx.firestore(), 'games/g_done'), game({ id: 'g_done', counted: true }));
    });
    const mine = doc(host, 'games/g_1');
    await assertSucceeds(getDoc(doc(host, `stats/${HOST}`)));
    await assertFails(getDoc(doc(other, `stats/${HOST}`)));
    await assertFails(setDoc(doc(host, `stats/${HOST}`), { games: 99 }));
    const { hostSnapshot } = game();
    await assertSucceeds(updateDoc(mine, { hostSnapshot: { ...hostSnapshot, games: 2 } }));
    await assertFails(updateDoc(mine, { hostSnapshot: { ...hostSnapshot, games: 3 } }));
    await assertSucceeds(updateDoc(mine, { startsAt: Date.now() + 1e7 }));
    await assertFails(updateDoc(mine, { startsAt: Date.now() - 1e7 }));
    await assertFails(updateDoc(mine, { counted: true }));
    await assertFails(updateDoc(doc(host, 'games/g_done'), { club: 'A new game' }));
  });
  test('filing reports as someone else, or reading them', async () => {
    await assertFails(addDoc(collection(other, 'reports'), report()));
    await assertFails(getDocs(collection(host, 'reports')));
    await assertFails(addDoc(collection(host, 'reports'), report({ content: 'x'.repeat(4001) })));
    await assertFails(addDoc(collection(host, 'reports'), report({ extra: 1 })));
  });
  test('touching server-only data or unknown collections', async () => {
    for (const path of ['accounts/a', 'signInCodes/a', 'purchases/p', 'trials/a', 'rateLimits/a', 'admin/x']) {
      await assertFails(getDoc(doc(host, path)));
      await assertFails(setDoc(doc(host, path), { uid: HOST }));
      await assertFails(deleteDoc(doc(host, path)));
    }
    await assertFails(setDoc(doc(host, 'games/g_1/other/x'), { a: 1 }));
  });
});

test("the owner's switches: players can read them, never change them", async () => {
  await assertSucceeds(getDoc(doc(host, 'config/app')));
  await assertFails(setDoc(doc(host, 'config/app'), { tournamentsNeedPro: false }));
  await assertFails(getDoc(doc(host, 'config/other')));
  for (const db of [anon, guest]) await assertFails(getDoc(doc(db, 'config/app')));
});

describe('profile photos', () => {
  const jpeg = (size = 20000) => Bytes.fromUint8Array(new Uint8Array(size));
  const photo = (over = {}) => ({ jpeg: jpeg(), updatedAt: now(), ...over });
  const mine = `photos/${HOST}`;
  beforeEach(() => seed(`users/${HOST}`, profile()));

  test('players add, change and remove their own, and others see it', async () => {
    await assertSucceeds(setDoc(doc(host, mine), photo()));
    await assertSucceeds(getDoc(doc(other, mine)));
    await assertSucceeds(setDoc(doc(host, mine), photo({ jpeg: jpeg(100000) })));
    await assertSucceeds(deleteDoc(doc(host, mine)));
    await assertSucceeds(getDoc(doc(other, mine))); // that there is none
  });
  test("nobody touches someone else's, and strangers see none", async () => {
    await seed(mine, photo());
    await assertFails(setDoc(doc(other, mine), photo()));
    await assertFails(deleteDoc(doc(other, mine)));
    for (const db of [anon, guest]) {
      await assertFails(getDoc(doc(db, mine)));
      await assertFails(setDoc(doc(db, mine), photo()));
    }
    await assertFails(getDocs(collection(other, 'photos')));
  });
  test('only small ones are accepted, with nothing else', async () => {
    for (const bad of [{ jpeg: jpeg(100001) }, { jpeg: jpeg(0) }, { jpeg: '/9j/' },
      { extra: 1 }, { removed: false }, { updatedAt: new Date(0) }]) {
      await assertFails(setDoc(doc(host, mine), photo(bad)));
    }
  });
  test('one that was taken down stays down', async () => {
    await seed(mine, { removed: true });
    await assertFails(setDoc(doc(host, mine), photo()));
    await assertFails(updateDoc(doc(host, mine), photo({ removed: deleteField() })));
    await assertFails(deleteDoc(doc(host, mine)));
  });
  test('none can be added once the account is deleted', async () => {
    await env.withSecurityRulesDisabled((c) => deleteDoc(doc(c.firestore(), `users/${HOST}`)));
    await assertFails(setDoc(doc(host, mine), photo()));
  });
});

describe('tournaments', () => {
  const tournament = (over = {}) => ({
    organiserUid: HOST, status: 'live', registration: 'open', startsOn: '2027-01-02',
    memberUids: [HOST, JOINER], teams: [], ...over,
  });
  const match = (over = {}) => ({
    id: 'k1_0', a: 't1', b: 't2', court: 1, startsAt: new Date(), points: 'ab', live: true, result: null, ...over,
  });
  const M = 'tournaments/open/matches/k1_0';
  beforeEach(async () => {
    await seed('tournaments/open', tournament());
    await seed('tournaments/invite', tournament({ registration: 'invite' }));
    await seed(M, match());
    await seed('tournaments/open/private/organiser', { code: 'ABCD2345', removedUids: [] });
    await seed('tournamentCodes/ABCD2345', { tournamentId: 'open' });
  });

  test('anyone signed in can watch; invite-only ones are not listed to others', async () => {
    const all = collection(other, 'tournaments');
    await assertSucceeds(getDocs(query(all, where('registration', '==', 'open'), orderBy('startsOn', 'desc'))));
    await assertSucceeds(getDocs(query(collection(joiner, 'tournaments'), where('memberUids', 'array-contains', JOINER))));
    await assertSucceeds(getDoc(doc(other, 'tournaments/invite')));
    await assertSucceeds(getDocs(collection(other, 'tournaments/open/matches')));
    await assertFails(getDocs(all));
    await assertFails(getDocs(query(all, where('registration', '==', 'invite'))));
    await assertFails(getDocs(query(all, where('memberUids', 'array-contains', JOINER))));
    for (const db of [anon, guest]) {
      await assertFails(getDoc(doc(db, 'tournaments/open')));
      await assertFails(getDoc(doc(db, M)));
    }
  });
  test('the invite code is only for the organiser', async () => {
    await assertSucceeds(getDoc(doc(host, 'tournaments/open/private/organiser')));
    await assertFails(getDoc(doc(joiner, 'tournaments/open/private/organiser')));
    await assertFails(getDoc(doc(host, 'tournamentCodes/ABCD2345')));
  });
  test('the chat is for the organiser and the players', async () => {
    const T = 'tournaments/chat';
    await seed(T, tournament({ memberUids: [HOST, JOINER, OTHER], playerUids: [JOINER] }));
    await seed(`${T}/messages/m1`, message(HOST));
    for (const [db, uid] of [[host, HOST], [joiner, JOINER]]) {
      await assertSucceeds(getDocs(query(collection(db, `${T}/messages`), orderBy('createdAt'))));
      await assertSucceeds(addDoc(collection(db, `${T}/messages`), message(uid)));
    }
    await assertFails(addDoc(collection(joiner, `${T}/messages`), message(HOST)));
    await assertFails(addDoc(collection(joiner, `${T}/messages`), message(JOINER, { text: 'x'.repeat(4001) })));
    await assertFails(updateDoc(doc(host, `${T}/messages/m1`), { text: 'changed' }));
    await assertFails(updateDoc(doc(other, T), { playerUids: [OTHER] }));
    // Invited or following, but not in a team.
    for (const db of [other, anon, guest]) {
      await assertFails(getDocs(collection(db, `${T}/messages`)));
      await assertFails(addDoc(collection(db, `${T}/messages`), message(OTHER)));
    }
    // One from before there were chats.
    await assertFails(getDocs(collection(joiner, 'tournaments/open/messages')));
    await assertSucceeds(getDocs(collection(host, 'tournaments/open/messages')));
  });
  test('nobody writes a tournament directly', async () => {
    await assertFails(setDoc(doc(pro, 'tournaments/mine'), tournament({ organiserUid: PRO })));
    await assertFails(updateDoc(doc(host, 'tournaments/open'), { champion: 't1' }));
    await assertFails(updateDoc(doc(joiner, 'tournaments/open'), { memberUids: [] }));
    await assertFails(deleteDoc(doc(host, 'tournaments/open')));
    await assertFails(setDoc(doc(host, 'tournaments/open/matches/new'), match()));
    await assertFails(deleteDoc(doc(host, M)));
  });
  test('the organiser adds and undoes one point at a time', async () => {
    const m = doc(host, M);
    await assertSucceeds(updateDoc(m, { points: 'aba' }));
    await assertSucceeds(updateDoc(m, { points: 'ab' }));
    await assertSucceeds(updateDoc(m, { court: 2, startsAt: new Date() }));
    for (const points of ['abab', 'bb', 'bba', 'b', '', 'abc', 5]) await assertFails(updateDoc(m, { points }));
    await assertFails(updateDoc(m, { result: { winner: 'a' } }));
    await assertFails(updateDoc(m, { a: 't9' }));
    await assertFails(updateDoc(m, { court: 0 }));
    await assertFails(updateDoc(doc(joiner, M), { points: 'aba' }));
  });
  test('the first point counts, and can be undone', async () => {
    await seed(M, match({ points: '' }));
    const m = doc(host, M);
    await assertFails(updateDoc(m, { points: 'ab' }));
    await assertSucceeds(updateDoc(m, { points: 'b' }));
    await assertFails(updateDoc(m, { points: 'a' }));
    await assertSucceeds(updateDoc(m, { points: '' }));
  });
  test('no scoring before the teams are known, after the result, or outside play', async () => {
    const add = () => updateDoc(doc(host, M), { points: 'aba' });
    await seed(M, match({ a: null }));
    await assertFails(add());
    await seed(M, match({ result: { winner: 'a' } }));
    await assertFails(add());
    await seed(M, match());
    await seed('tournaments/open', tournament({ status: 'cancelled' }));
    await assertFails(add());
  });
});

describe('alerts', () => {
  const alert = (over = {}) => ({ kind: 'friendRequest', title: 'T', body: 'B', read: false, ...over });
  test('are only for the player, who can only mark them as read', async () => {
    await seed(`users/${HOST}/alerts/a`, alert());
    const mine = doc(host, `users/${HOST}/alerts/a`);
    await assertSucceeds(getDocs(collection(host, `users/${HOST}/alerts`)));
    await assertFails(getDocs(collection(joiner, `users/${HOST}/alerts`)));
    await assertFails(updateDoc(doc(joiner, `users/${HOST}/alerts/a`), { read: true }));
    await assertFails(updateDoc(mine, { title: 'New' }));
    await assertFails(updateDoc(mine, { read: true, title: 'New' }));
    await assertSucceeds(updateDoc(mine, { read: true }));
    await assertFails(updateDoc(mine, { read: false }));
    await assertFails(setDoc(doc(host, `users/${HOST}/alerts/b`), alert()));
    await assertFails(setDoc(doc(joiner, `users/${HOST}/alerts/b`), alert()));
  });
  test('nobody can read the list that player search uses', async () => {
    await seed('directory/x', { words: ['x'], prefixes: ['x'] });
    await assertFails(getDocs(collection(host, 'directory')));
    await assertFails(getDoc(doc(host, 'directory/x')));
    await assertFails(setDoc(doc(host, `directory/${HOST}`), { words: [], prefixes: [] }));
  });
  test('nobody can read or add phones', async () => {
    await seed('devices/d', { uid: HOST, token: 'secret' });
    await assertFails(getDoc(doc(host, 'devices/d')));
    await assertFails(setDoc(doc(host, 'devices/e'), { uid: HOST, token: 'x' }));
  });
});

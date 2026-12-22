// Security regression tests for firestore.rules. Run with `npm test`.
// RULES_FILE=<path> runs the same suite against another version of the rules.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc, arrayRemove, collection, deleteDoc, deleteField, doc, FieldPath,
  getDoc, getDocs, increment, orderBy, query, serverTimestamp, setDoc,
  updateDoc, where, writeBatch,
} from 'firebase/firestore';

const rulesFile = process.env.RULES_FILE ?? '../../firestore.rules';
const HOST = 'u_host_1';
const JOINER = 'u_joiner_2';
const OTHER = 'u_other_3';
const DM = `${HOST}__${JOINER}`;

let env;
let db; // an anonymous sign-in, like every real user of the app
let guest; // not signed in

const now = () => serverTimestamp();
const player = { id: 'me', name: 'Test', handle: '@test', level: 1.5, isPro: false };
const game = (over = {}) => ({
  id: 'g_1', club: 'Club', area: 'DHA', when: 'Today', time: '7:00 PM',
  duration: '90 min', level: 'Regular', levelKey: 'regular', price: 1200,
  spots: 3, total: 4, hostId: 'me', playerIds: ['me'], vibe: 'Chill',
  court: 'Court 1 · Indoor', weather: 'Indoor', hot: false, totalCost: 4800,
  address: null, pinLat: null, pinLng: null, mapLink: null, autoApprove: false,
  hostSnapshot: player, playerSnapshots: {}, hostUid: HOST, createdAt: now(), ...over,
});
const joinRequest = (over = {}) => ({
  userId: JOINER, playerSnapshot: player, note: '', status: 'pending', createdAt: now(), ...over,
});
const message = (over = {}) => ({
  fromUid: HOST, text: 'hi', t: '7:00 PM', createdAt: now(), ...over,
});
const report = (over = {}) => ({
  reporterUid: HOST, reportedUid: JOINER, reason: 'Spam or fake profile',
  content: null, createdAt: now(), ...over,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-padel-partner',
    firestore: { rules: readFileSync(new URL(rulesFile, import.meta.url), 'utf8') },
  });
  db = env.authenticatedContext('anon-firebase-uid').firestore();
  guest = env.unauthenticatedContext().firestore();
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    await setDoc(doc(d, 'games/g_1'), game({ playerIds: ['me', JOINER], playerSnapshots: { [JOINER]: player } }));
    await setDoc(doc(d, `games/g_1/requests/${JOINER}`), joinRequest());
    await setDoc(doc(d, 'games/g_1/messages/m1'), message());
    await setDoc(doc(d, `dms/${DM}/messages/m1`), message());
    await setDoc(doc(d, `users/${HOST}/friends/${JOINER}`), { status: 'pending_in', otherUid: JOINER, otherSnapshot: player, updatedAt: now() });
  });
});

describe('app flows keep working', () => {
  test('browse, publish, edit and cancel a game', async () => {
    await assertSucceeds(getDocs(query(collection(db, 'games'), orderBy('createdAt', 'desc'))));
    await assertSucceeds(setDoc(doc(db, 'games/g_2'), game({ id: 'g_2' })));
    await assertSucceeds(setDoc(doc(db, 'games/g_2'), game({ id: 'g_2', spots: 2 })));
    await assertSucceeds(deleteDoc(doc(db, 'games/g_2')));
  });
  test('a game saved before hostUid existed can be backfilled', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const { hostUid, ...legacy } = game();
      await setDoc(doc(ctx.firestore(), 'games/g_1'), legacy);
    });
    await assertSucceeds(setDoc(doc(db, 'games/g_1'), game()));
  });
  test('request to join, get a decision, and ask again', async () => {
    const ref = doc(db, `games/g_1/requests/${OTHER}`);
    await assertSucceeds(setDoc(ref, joinRequest({ userId: OTHER })));
    await assertSucceeds(getDocs(query(collection(db, 'games/g_1/requests'), where('status', '==', 'pending'))));
    await assertSucceeds(updateDoc(ref, { status: 'declined' }));
    await assertSucceeds(setDoc(ref, joinRequest({ userId: OTHER })));
    await assertSucceeds(updateDoc(ref, { status: 'approved' }));
  });
  test('game chat and direct messages', async () => {
    for (const path of ['games/g_1/messages', `dms/${DM}/messages`]) {
      await assertSucceeds(addDoc(collection(db, path), message()));
      await assertSucceeds(addDoc(collection(db, path), message({ fromUid: JOINER })));
      await assertSucceeds(getDocs(query(collection(db, path), orderBy('createdAt'))));
    }
  });
  test('friend request, accept and remove', async () => {
    const mine = doc(db, `users/${HOST}/friends/${OTHER}`);
    const theirs = doc(db, `users/${OTHER}/friends/${HOST}`);
    let b = writeBatch(db);
    b.set(mine, { status: 'pending_out', otherUid: OTHER, otherSnapshot: null, updatedAt: now() });
    b.set(theirs, { status: 'pending_in', otherUid: HOST, otherSnapshot: player, updatedAt: now() });
    await assertSucceeds(b.commit());
    b = writeBatch(db);
    b.set(theirs, { status: 'friends', otherUid: HOST, updatedAt: now() }, { merge: true });
    b.set(mine, { status: 'friends', otherUid: OTHER, otherSnapshot: player, updatedAt: now() }, { merge: true });
    await assertSucceeds(b.commit());
    b = writeBatch(db);
    b.delete(mine); b.delete(theirs);
    await assertSucceeds(b.commit());
  });
  test('report a user, with and without a message', async () => {
    await assertSucceeds(addDoc(collection(db, 'reports'), report()));
    await assertSucceeds(addDoc(collection(db, 'reports'), report({ content: 'bad message' })));
  });
  test('account deletion', async () => {
    await assertSucceeds(updateDoc(doc(db, 'games/g_1'),
      'playerIds', arrayRemove(JOINER), 'spots', increment(1),
      new FieldPath('playerSnapshots', JOINER), deleteField()));
    await assertSucceeds(getDocs(query(collection(db, 'games/g_1/messages'), where('fromUid', '==', HOST))));
    for (const path of ['games/g_1/messages/m1', `games/g_1/requests/${JOINER}`, 'games/g_1',
      `dms/${DM}/messages/m1`, `users/${HOST}/friends/${JOINER}`]) {
      await assertSucceeds(deleteDoc(doc(db, path)));
    }
  });
});

describe('attacks are rejected', () => {
  test('callers who are not signed in', async () => {
    await assertFails(getDocs(collection(guest, 'games')));
    await assertFails(getDocs(collection(guest, `dms/${DM}/messages`)));
    await assertFails(setDoc(doc(guest, 'games/g_9'), game({ id: 'g_9' })));
  });
  test('taking over a game by swapping its host', async () => {
    await assertFails(setDoc(doc(db, 'games/g_1'), game({ hostUid: OTHER })));
    await assertFails(updateDoc(doc(db, 'games/g_1'), { hostUid: OTHER }));
    await assertFails(updateDoc(doc(db, 'games/g_1'), { hostUid: deleteField() }));
  });
  test('publishing a malformed or oversized game', async () => {
    await assertFails(setDoc(doc(db, 'games/g_9'), game()));
    await assertFails(setDoc(doc(db, 'games/g_1'), game({ club: 'x'.repeat(201) })));
    await assertFails(setDoc(doc(db, 'games/g_1'), game({ playerIds: Array(9).fill('u') })));
  });
  test('creating a join request that is already approved', async () => {
    await assertFails(setDoc(doc(db, `games/g_1/requests/${OTHER}`), joinRequest({ userId: OTHER, status: 'approved' })));
  });
  test('altering who made a join request', async () => {
    await assertFails(setDoc(doc(db, `games/g_1/requests/${OTHER}`), joinRequest()));
    await assertFails(updateDoc(doc(db, `games/g_1/requests/${JOINER}`), { userId: OTHER, status: 'approved' }));
  });
  test('rewriting a sent message', async () => {
    await assertFails(updateDoc(doc(db, 'games/g_1/messages/m1'), { text: 'forged' }));
    await assertFails(updateDoc(doc(db, `dms/${DM}/messages/m1`), { text: 'forged' }));
  });
  test('posting to a DM as someone outside it', async () => {
    await assertFails(addDoc(collection(db, `dms/${DM}/messages`), message({ fromUid: OTHER })));
  });
  test('oversized, backdated or padded messages', async () => {
    const c = collection(db, 'games/g_1/messages');
    await assertFails(addDoc(c, message({ text: 'x'.repeat(4001) })));
    await assertFails(addDoc(c, message({ createdAt: new Date(0) })));
    await assertFails(addDoc(c, message({ extra: 'x' })));
  });
  test('malformed friend entries', async () => {
    const ref = doc(db, `users/${HOST}/friends/${OTHER}`);
    await assertFails(setDoc(ref, { status: 'admin', otherUid: OTHER, updatedAt: now() }));
    await assertFails(setDoc(ref, { status: 'friends', otherUid: JOINER, updatedAt: now() }));
  });
  test('reading, editing or padding abuse reports', async () => {
    await assertFails(getDocs(collection(db, 'reports')));
    await assertFails(addDoc(collection(db, 'reports'), report({ content: 'x'.repeat(4001) })));
    await assertFails(addDoc(collection(db, 'reports'), report({ extra: 1 })));
  });
  test('using collections the app does not have', async () => {
    await assertFails(setDoc(doc(db, 'admin/x'), { a: 1 }));
    await assertFails(setDoc(doc(db, 'games/g_1/other/x'), { a: 1 }));
    await assertFails(setDoc(doc(db, `users/${HOST}/other/x`), { a: 1 }));
  });
});

// These are open vulnerabilities, not desired behaviour. They can only be
// closed once sign-in is verified by a server. When that lands, each `todo`
// starts passing and should become a normal test.
describe('KNOWN OPEN until sign-in is server-verified', () => {
  const todo = { todo: 'needs server-verified sign-in' };
  test('a stranger reads a private chat', todo, () =>
    assertFails(getDocs(collection(db, `dms/${DM}/messages`))));
  test('a stranger sends a message as someone else', todo, () =>
    assertFails(addDoc(collection(db, `dms/${DM}/messages`), message())));
  test('a stranger deletes a game', todo, () =>
    assertFails(deleteDoc(doc(db, 'games/g_1'))));
  test('a stranger reads a friend list', todo, () =>
    assertFails(getDocs(collection(db, `users/${HOST}/friends`))));
  test('a joiner approves their own request', todo, () =>
    assertFails(updateDoc(doc(db, `games/g_1/requests/${JOINER}`), { status: 'approved' })));
});

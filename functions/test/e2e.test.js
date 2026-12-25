// The deployed shape: real HTTP calls to the functions emulator.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

const PROJECT = 'demo-padel-partner';
const call = async (name, data, idToken) => {
  const res = await fetch(`http://127.0.0.1:5001/${PROJECT}/us-central1/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(idToken && { Authorization: `Bearer ${idToken}` }) },
    body: JSON.stringify({ data }),
  });
  return { status: res.status, ...(await res.json()) };
};
const identity = async (method, body) => (await fetch(
  `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:${method}?key=x`,
  { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ...body, returnSecureToken: true }) })).json();

test('sign in with an emailed code, then use the server', async () => {
  const email = 'reviewer@example.com'; // its code is known, so no inbox is needed
  assert.equal((await call('requestSignInCode', { email })).status, 200);
  assert.equal((await call('verifySignInCode', { email, code: '000000' })).status, 403);
  const { result } = await call('verifySignInCode', { email, code: '246810' });
  assert.equal(result.profile.name, 'App Reviewer');

  const { idToken } = await identity('signInWithCustomToken', { token: result.token });
  assert.ok(idToken);
  assert.equal((await call('startChat', { otherUid: 'nobody' }, idToken)).status, 404);
  assert.equal((await call('tournament', { action: 'useCode', code: 'AAAAAAAA' }, idToken)).status, 404);
  assert.equal((await call('verifyPurchase', { platform: 'ios', proof: 'fake' }, idToken)).status, 400);
  assert.equal((await call('claimCoupon', { code: 'WRONG' }, idToken)).status, 404);
  assert.equal((await call('listCoupons', {}, idToken)).status, 403);
  assert.equal((await call('deleteAccount', {}, idToken)).status, 200);
});

test('callers without a verified email are refused', async () => {
  const { idToken } = await identity('signUp', {}); // anonymous
  assert.ok(idToken);
  for (const name of ['createGame', 'requestToJoin', 'inviteToGame', 'endInvite', 'startChat', 'searchPlayers', 'searchPlaces', 'placeLocation',
    'deleteAccount', 'verifyPurchase', 'tournament', 'claimCoupon', 'createCoupon', 'listCoupons', 'stopCoupon',
    'registerDevice', 'forgetDevice']) {
    assert.equal((await call(name, {}, idToken)).status, 401, name);
    assert.equal((await call(name, {})).status, 401, name);
  }
});

test('forged App Store notifications are refused', async () => {
  const url = `http://127.0.0.1:5001/${PROJECT}/us-central1/appStoreNotifications`;
  const res = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"signedPayload":"a.b.c"}' });
  assert.equal(res.status, 400);
  assert.equal((await fetch(url)).status, 400);
});

test('writing to the database adds the alerts', async () => {
  initializeApp({ projectId: PROJECT });
  const db = getFirestore();
  for (const uid of ['host', 'ali', 'sara']) await db.doc(`users/${uid}`).set({ name: uid });
  await db.doc('users/host/friends/sara').set({ status: 'friends', otherUid: 'sara' });
  await db.doc('users/sara/friends/host').set({ status: 'friends', otherUid: 'host' });
  await db.doc('games/g').set({ startsAt: Date.now() + 86400e3, club: 'Padel Up', when: 'Today', time: '7:00 PM', hostUid: 'host', playerIds: ['me'] });
  await db.doc('games/g/requests/ali').set({ userId: 'ali', status: 'pending' });
  await db.doc('users/ali/friends/host').set({ status: 'pending_in', otherUid: 'host' });
  const first = async (uid) => {
    for (let i = 0; i < 100; i++) {
      const [d] = (await db.collection(`users/${uid}/alerts`).get()).docs;
      if (d) return d.data().kind;
      await new Promise((r) => { setTimeout(r, 200); });
    }
    return null;
  };
  assert.deepEqual([await first('host'), await first('ali'), await first('sara')],
    ['joinRequest', 'friendRequest', 'gameHosted']);
});

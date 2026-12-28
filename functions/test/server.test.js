// The server's own logic against the Firestore and Auth emulators.
import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { deleteAccount } from '../src/account.js';
import { requestCode, verifyCode } from '../src/auth.js';
import { claimCoupon, createCoupon, listCoupons, stopCoupon } from '../src/coupons.js';
import {
  countFinishedGames, createGame, endInvite, inviteToGame, positionsWith, requestToJoin, startChat,
} from '../src/games.js';
import { placeLocation, searchPlaces } from '../src/places.js';
import { indexPlayer, searchPlayers } from '../src/players.js';
import { applyPurchase } from '../src/purchases.js';
import { sha256 } from '../src/shared.js';

const PROJECT = 'demo-padel-partner';
assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'run with `npm run test:emulator`');
initializeApp({ projectId: PROJECT });
const db = getFirestore();
const auth = getAuth();

const DAY = 86400e3;
let now; let sent; let ctx;
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: 'DELETE' });
  now = new Date('2026-12-23T10:00:00Z');
  sent = [];
  ctx = {
    db, auth, secret: 's', reviewer: { email: 'Reviewer@Example.com', code: '246810' },
    sendEmail: async (to, code) => { sent.push({ to, code }); },
    get now() { return now; },
  };
});

const reason = (r) => (e) => e.details?.reason === r;
const status = (c) => (e) => e.code === c;
const later = (ms) => { now = new Date(now.getTime() + ms); };
const askCode = async (email, ip = '1.1.1.1') => {
  await requestCode(ctx, { email, ip });
  return sent.at(-1)?.code;
};
const uidOf = (token) => JSON.parse(Buffer.from(token.split('.')[1], 'base64url')).uid;
const signIn = async (email, ip = '1.1.1.1') => {
  const r = await verifyCode(ctx, { email, code: await askCode(email, ip), ip });
  return { ...r, uid: uidOf(r.token) };
};
const profile = (name) => ({ id: 'me', name, handle: '@x', level: 2, tier: 'regular', badge: 'Regular',
  avatarColor: 1, initials: 'X', city: 'Karachi', wins: 0, games: 0, age: 30, gender: 'M', tags: {} });
const player = async (name) => {
  const { uid } = await signIn(`${name}@example.com`, name);
  await db.doc(`users/${uid}`).set(profile(name));
  return uid;
};
const befriend = (a, b) => Promise.all([[a, b], [b, a]].map(([x, y]) =>
  db.doc(`users/${x}/friends/${y}`).set({ status: 'friends', otherUid: y })));
const endTrial = (uid) => db.doc(`entitlements/${uid}`).update({ trialEndsAt: new Date(now.getTime() - 1) });
const game = (id) => ({ id, club: 'C', area: 'A', when: 'Today', time: '7', duration: '90 min',
  level: 'Regular', levelKey: 'regular', price: 100, spots: 3, total: 4, vibe: 'Social', court: '1', weather: 'Indoor' });
const count = async (path) => (await db.collection(path).get()).size;

describe('sign-in', () => {
  test('a correct code signs in, once, and the same email is always the same account', async () => {
    const code = await askCode(' Ali@Example.com ');
    assert.match(code, /^\d{6}$/);
    assert.equal(sent[0].to, 'ali@example.com');
    const first = await verifyCode(ctx, { email: 'ali@example.com', code, ip: 'x' });
    assert.equal(first.profile, null);
    await assert.rejects(verifyCode(ctx, { email: 'ali@example.com', code, ip: 'x' }), reason('expired'));
    assert.equal((await signIn('ALI@example.com')).uid, uidOf(first.token));
  });
  test('five wrong guesses lock the code, even in parallel', async () => {
    const code = await askCode('a@b.co');
    const wrong = code === '000000' ? '111111' : '000000';
    const guess = (c) => verifyCode(ctx, { email: 'a@b.co', code: c, ip: 'x' });
    const results = await Promise.allSettled(Array.from({ length: 8 }, () => guess(wrong)));
    assert.ok(results.every((r) => r.status === 'rejected'));
    await assert.rejects(guess(code), reason('locked'));
  });
  test('codes expire after ten minutes', async () => {
    const code = await askCode('a@b.co');
    later(10 * 60e3 + 1);
    await assert.rejects(verifyCode(ctx, { email: 'a@b.co', code, ip: 'x' }), reason('expired'));
  });
  test('a new code cancels the one before it', async () => {
    const old = await askCode('a@b.co');
    const code = await askCode('a@b.co');
    if (old !== code) {
      await assert.rejects(verifyCode(ctx, { email: 'a@b.co', code: old, ip: 'x' }), reason('wrong'));
    }
    assert.ok((await verifyCode(ctx, { email: 'a@b.co', code, ip: 'x' })).token);
  });
  test("one person's code doesn't work for another email", async () => {
    const code = await askCode('a@b.co');
    await askCode('c@d.co');
    if (sent[1].code === code) return;
    await assert.rejects(verifyCode(ctx, { email: 'c@d.co', code, ip: 'x' }), reason('wrong'));
  });
  test('codes are stored scrambled', async () => {
    const code = await askCode('a@b.co');
    const stored = (await db.doc(`signInCodes/${sha256('a@b.co')}`).get()).data();
    assert.ok(!JSON.stringify(stored).includes(code));
  });
  test('requests are limited per email and per address', async () => {
    for (let i = 0; i < 10; i++) await askCode('a@b.co', `ip${i}`);
    await assert.rejects(askCode('a@b.co', 'new'), reason('rate_limit'));
    for (let i = 0; i < 40; i++) await askCode(`u${i}@b.co`, 'same');
    await assert.rejects(askCode('z@b.co', 'same'), reason('rate_limit'));
    later(DAY);
    await askCode('a@b.co', 'same');
  });
  test('bad input is refused', async () => {
    for (const email of [null, {}, 'x', 'a b@c.d', `${'a'.repeat(255)}@b.co`]) {
      await assert.rejects(requestCode(ctx, { email, ip: 'x' }), status('invalid-argument'));
    }
    await assert.rejects(verifyCode(ctx, { email: 'a@b.co', code: 123456, ip: 'x' }), status('invalid-argument'));
  });
  test('if the email fails to send, no code is left behind', async () => {
    ctx.sendEmail = async () => { throw new Error('down'); };
    await assert.rejects(askCode('a@b.co'), status('unavailable'));
    assert.equal(await count('signInCodes'), 0);
  });
});

describe('reviewer login', () => {
  const email = 'reviewer@example.com';
  test('uses its fixed code, sends no email and has sample content', async () => {
    await requestCode(ctx, { email, ip: 'x' });
    assert.equal(sent.length, 0);
    const r = await verifyCode(ctx, { email, code: '246810', ip: 'x' });
    assert.equal(r.profile.name, 'App Reviewer');
    const uid = uidOf(r.token);
    assert.equal(await count(`users/${uid}/friends`), 1);
    assert.equal((await db.doc(`entitlements/${uid}`).get()).data().proExpiresAt, undefined);
  });
  test('the fixed code works for nobody else, and guessing is limited', async () => {
    const code = await askCode('a@b.co');
    if (code !== '246810') {
      await assert.rejects(verifyCode(ctx, { email: 'a@b.co', code: '246810', ip: 'x' }), reason('wrong'));
    }
    await requestCode(ctx, { email, ip: 'x' });
    for (let i = 0; i < 5; i++) {
      await assert.rejects(verifyCode(ctx, { email, code: '000000', ip: 'x' }));
    }
    await assert.rejects(verifyCode(ctx, { email, code: '246810', ip: 'x' }), reason('locked'));
  });
  test('can be switched off', async () => {
    ctx.reviewer = { email: 'off', code: 'off' };
    await requestCode(ctx, { email, ip: 'x' });
    assert.equal(sent.length, 1);
  });
});

describe('free limits', () => {
  test('free players host two games a month, counted in Pakistan time', async () => {
    const uid = await player('host');
    await endTrial(uid);
    now = new Date('2026-12-31T18:59:00Z'); // 23:59 in Pakistan
    await createGame(ctx, uid, game('g1'));
    await createGame(ctx, uid, game('g1')); // a retry isn't counted twice
    await createGame(ctx, uid, game('g2'));
    await assert.rejects(createGame(ctx, uid, game('g3')), reason('free_limit'));
    later(60e3);
    await createGame(ctx, uid, game('g3'));
  });
  test('hosting twice at the same moment does not beat the limit', async () => {
    const uid = await player('host');
    await endTrial(uid);
    const results = await Promise.allSettled(
      ['a', 'b', 'c', 'd'].map((id) => createGame(ctx, uid, game(id))));
    assert.equal(results.filter((r) => r.status === 'fulfilled').length, 2);
  });
  test('no limits in the 23-day trial, then limits apply', async () => {
    const uid = await player('host');
    for (let i = 0; i < 4; i++) await createGame(ctx, uid, game(`g${i}`));
    later(23 * DAY - 1000);
    await createGame(ctx, uid, game('late'));
    later(2000);
    now = new Date('2027-01-20T00:00:00Z');
    await createGame(ctx, uid, game('j1'));
    await assert.rejects(createGame(ctx, uid, game('j2')), reason('free_limit'));
  });
  test('free players join four games; declined requests are given back', async () => {
    const host = await player('host');
    const uid = await player('joiner');
    await endTrial(uid);
    for (let i = 0; i < 6; i++) await createGame(ctx, host, game(`g${i}`));
    for (let i = 0; i < 4; i++) await requestToJoin(ctx, uid, { gameId: `g${i}` });
    await requestToJoin(ctx, uid, { gameId: 'g0' }); // already asked
    await assert.rejects(requestToJoin(ctx, uid, { gameId: 'g4' }), reason('free_limit'));
    await db.doc(`games/g0/requests/${uid}`).update({ status: 'declined' });
    await requestToJoin(ctx, uid, { gameId: 'g4' });
    await assert.rejects(requestToJoin(ctx, uid, { gameId: 'g5' }), reason('free_limit'));
  });
  test('free players start five chats, but can always reply', async () => {
    const uid = await player('starter');
    await endTrial(uid);
    const others = [];
    for (let i = 0; i < 7; i++) others.push(await player(`p${i}`));
    await assert.rejects(startChat(ctx, uid, { otherUid: others[0] }), status('failed-precondition'));
    for (const other of others) await befriend(uid, other);
    for (let i = 0; i < 5; i++) await startChat(ctx, uid, { otherUid: others[i] });
    await startChat(ctx, uid, { otherUid: others[0] });
    await assert.rejects(startChat(ctx, uid, { otherUid: others[5] }), reason('free_limit'));
    await startChat(ctx, others[6], { otherUid: uid });
    await startChat(ctx, uid, { otherUid: others[6] });
    await db.doc(`users/${uid}/friends/${others[6]}`).delete();
    await assert.rejects(startChat(ctx, uid, { otherUid: others[6] }), status('failed-precondition'));
  });
  test('the server, not the app, decides host, line-up and gold tick', async () => {
    const uid = await player('host');
    await createGame(ctx, uid, { ...game('g'), hostUid: 'victim', playerIds: ['victim'], extra: 1,
      hostSnapshot: { name: 'Fake', isPro: true } });
    const g = (await db.doc('games/g').get()).data();
    assert.equal(g.hostUid, uid);
    assert.deepEqual(g.playerIds, ['me']);
    assert.equal(g.hostSnapshot.name, 'host');
    assert.equal(g.hostSnapshot.isPro, false);
    assert.equal('extra' in g, false);
    await assert.rejects(createGame(ctx, await player('b'), game('g')), status('already-exists'));
    await assert.rejects(createGame(ctx, uid, { ...game('a/b') }), status('invalid-argument'));
    await assert.rejects(requestToJoin(ctx, uid, { gameId: 'g' }), status('failed-precondition'));
  });
});

describe('place search', () => {
  const session = 'a'.repeat(32);
  const google = (reply) => {
    const calls = [];
    return { calls, request: async (o) => { calls.push(o); if (reply instanceof Error) throw reply; return reply; } };
  };
  const prediction = { placeId: 'p1', text: { text: 'Padel Up, Karachi' },
    structuredFormat: { mainText: { text: 'Padel Up' }, secondaryText: { text: 'Karachi' } } };

  test('returns suggestions in Pakistan, near the given point', async () => {
    const g = google({ suggestions: [{ placePrediction: prediction }, { queryPrediction: {} }] });
    const r = await searchPlaces({ db, now, request: g.request }, 'u1',
      { input: ' padel ', session, lat: 24.86, lng: 67 });
    assert.deepEqual(r, { places: [{ id: 'p1', name: 'Padel Up', address: 'Karachi' }] });
    assert.equal(g.calls[0].data.input, 'padel');
    assert.deepEqual(g.calls[0].data.includedRegionCodes, ['pk']);
    assert.deepEqual(g.calls[0].data.locationBias.circle.center, { latitude: 24.86, longitude: 67 });
  });

  test('short searches cost nothing and bad input is refused', async () => {
    const g = google({});
    const c = { db, now, request: g.request };
    assert.deepEqual(await searchPlaces(c, 'u1', { input: 'pa', session }), { places: [] });
    assert.deepEqual(await searchPlaces(c, 'u1', { input: 'nothing', session }), { places: [] });
    assert.equal(g.calls.length, 1);
    await assert.rejects(searchPlaces(c, 'u1', { input: 'x'.repeat(101), session }), status('invalid-argument'));
    await assert.rejects(searchPlaces(c, 'u1', { input: 'padel', session: 'a&b' }), status('invalid-argument'));
    await assert.rejects(placeLocation(c, 'u1', { id: '../x', session }), status('invalid-argument'));
    assert.equal(g.calls.length, 1);
  });

  test('one player cannot run up the Google bill', async () => {
    const g = google({});
    const c = { db, now, request: g.request };
    await db.doc(`rateLimits/${sha256('places:u1')}`).set(
      { count: 200, expiresAt: new Date(now.getTime() + 1000) });
    await assert.rejects(searchPlaces(c, 'u1', { input: 'padel', session }), reason('rate_limit'));
    await searchPlaces(c, 'u2', { input: 'padel', session });
    assert.equal(g.calls.length, 1);
  });

  test('finds where a place is, and hides Google errors', async () => {
    const g = google({ location: { latitude: 24.8, longitude: 67.1 } });
    assert.deepEqual(await placeLocation({ db, now, request: g.request }, 'u1', { id: 'p1', session }),
      { lat: 24.8, lng: 67.1 });
    assert.match(g.calls[0].url, /places\/p1\?sessionToken=a{32}$/);
    const broken = google(Object.assign(new Error('secret detail'), { response: { status: 403 } }));
    await assert.rejects(placeLocation({ db, now, request: broken.request }, 'u1', { id: 'p1', session }),
      (e) => e.code === 'unavailable' && !e.message.includes('secret'));
  });
});

describe('purchases', () => {
  const buy = (over = {}) => ({ platform: 'ios', id: 't1', productId: 'padel_pro_monthly',
    expiresAt: new Date(now.getTime() + 30 * DAY), revoked: false, current: false, ...over });
  test('a verified purchase gives Pro until it expires', async () => {
    const uid = await player('payer');
    await endTrial(uid);
    const r = await applyPurchase(ctx, buy({ accountUid: uid.toUpperCase() }), uid);
    assert.equal(r.plan, 'pro');
    for (let i = 0; i < 3; i++) await createGame(ctx, uid, game(`g${i}`));
    assert.equal((await db.doc('games/g0').get()).data().hostSnapshot.isPro, true);
    later(31 * DAY);
    await createGame(ctx, uid, game('j0'));
    await createGame(ctx, uid, game('j1'));
    await assert.rejects(createGame(ctx, uid, game('j2')), reason('free_limit'));
  });
  test('one purchase cannot be shared between accounts', async () => {
    const [a, b] = [await player('a'), await player('b')];
    await assert.rejects(applyPurchase(ctx, buy({ accountUid: a }), b), reason('other_account'));
    await applyPurchase(ctx, buy(), a);
    await assert.rejects(applyPurchase(ctx, buy(), b), reason('other_account'));
  });
  test('a refund removes Pro, and the old proof cannot bring it back', async () => {
    const uid = await player('a');
    await endTrial(uid);
    const proof = buy();
    await applyPurchase(ctx, proof, uid);
    const refund = await applyPurchase(ctx, { ...proof, revoked: true });
    assert.equal(refund.plan, 'free');
    assert.equal((await applyPurchase(ctx, proof, uid)).plan, 'free');
    const renewed = buy({ expiresAt: new Date(now.getTime() + 60 * DAY) });
    assert.equal((await applyPurchase(ctx, renewed, uid)).plan, 'pro');
  });
  test('an old proof cannot shorten a renewal; Google can end one early', async () => {
    const uid = await player('a');
    await endTrial(uid);
    const old = buy();
    const long = buy({ expiresAt: new Date(now.getTime() + 60 * DAY) });
    await applyPurchase(ctx, long, uid);
    assert.equal((await applyPurchase(ctx, old, uid)).expiresAt, long.expiresAt.getTime());
    const play = { ...buy({ id: 'play', expiresAt: new Date(now.getTime() + 90 * DAY) }), platform: 'android', current: true };
    await applyPurchase(ctx, play, uid);
    assert.equal((await applyPurchase(ctx, { ...play, expiresAt: null })).plan, 'free');
  });
  test('a running subscription moves to a new account after deleting the old one', async () => {
    const old = await player('payer');
    const proof = buy({ accountUid: old });
    await applyPurchase(ctx, proof, old);
    await deleteAccount(ctx, old);
    const [again, other] = [await player('payer'), await player('other')];
    assert.equal((await applyPurchase(ctx, proof, again)).plan, 'pro');
    await assert.rejects(applyPurchase(ctx, proof, other), reason('other_account'));
  });
  test('deleting an account does not make a refunded purchase usable', async () => {
    const uid = await player('payer');
    const proof = buy({ accountUid: uid });
    await applyPurchase(ctx, proof, uid);
    await deleteAccount(ctx, uid);
    await applyPurchase(ctx, { ...proof, revoked: true }); // refunded afterwards
    const again = await player('payer');
    await endTrial(again);
    assert.equal((await applyPurchase(ctx, proof, again)).plan, 'free');
  });
  test('expired and unknown purchases give nothing', async () => {
    const uid = await player('a');
    await endTrial(uid);
    assert.equal((await applyPurchase(ctx, buy({ expiresAt: new Date(now.getTime() - 1) }), uid)).plan, 'free');
    await assert.rejects(applyPurchase(ctx, buy({ productId: 'x' }), uid), status('invalid-argument'));
    assert.equal(await applyPurchase(ctx, buy({ id: 'never seen' })), null);
  });
});

describe('coupons', () => {
  const owner = async () => {
    const uid = await player('owner');
    await db.doc(`entitlements/${uid}`).update({ owner: true });
    return uid;
  };
  const coupon = async (over = {}) => createCoupon(ctx, await owner(),
    { maxClaims: 5, expiresAt: now.getTime() + 60 * DAY, ...over });
  const subscription = (days) => ({ platform: 'android', id: 's', productId: 'padel_pro_monthly',
    expiresAt: new Date(now.getTime() + days * DAY), revoked: false, current: true, autoRenews: true });

  test('gives 14 days of Pro that end by themselves', async () => {
    const { code } = await coupon();
    assert.match(code, /^[2-9A-HJ-NP-Z]{8}$/);
    const uid = await player('p');
    await endTrial(uid);
    const r = await claimCoupon(ctx, uid, { code: ` ${code.slice(0, 4)}-${code.slice(4).toLowerCase()} ` });
    assert.deepEqual([r.plan, r.expiresAt, r.couponEndsAt, r.autoRenews],
      ['pro', now.getTime() + 14 * DAY, now.getTime() + 14 * DAY, false]);
    for (let i = 0; i < 3; i++) await createGame(ctx, uid, game(`g${i}`));
    assert.equal((await db.doc('games/g0').get()).data().hostSnapshot.isPro, true);
    later(14 * DAY); // January, so a new month's allowance
    for (let i = 0; i < 2; i++) await createGame(ctx, uid, game(`j${i}`));
    assert.equal((await db.doc('games/j0').get()).data().hostSnapshot.isPro, false);
    await assert.rejects(createGame(ctx, uid, game('j2')), reason('free_limit'));
  });
  test('works once per person, even with a new account or two taps at once', async () => {
    const { code } = await coupon();
    const uid = await player('p');
    const taps = await Promise.allSettled([1, 2, 3].map(() => claimCoupon(ctx, uid, { code })));
    assert.equal(taps.filter((t) => t.status === 'fulfilled').length, 1);
    assert.equal((await db.doc(`coupons/${code}`).get()).data().claims, 1);
    await deleteAccount(ctx, uid);
    await assert.rejects(claimCoupon(ctx, await player('p'), { code }), reason('claimed'));
  });
  test('the limit on uses holds when players claim at the same moment', async () => {
    const { code } = await coupon({ maxClaims: 2 });
    const uids = [];
    for (const n of ['a', 'b', 'c', 'd']) uids.push(await player(n));
    const all = await Promise.allSettled(uids.map((u) => claimCoupon(ctx, u, { code })));
    assert.equal(all.filter((t) => t.status === 'fulfilled').length, 2);
    assert.ok(all.filter((t) => t.status === 'rejected').every((t) => t.reason.details.reason === 'used_up'));
  });
  test('expired, stopped and made-up codes are refused, and guessing is limited', async () => {
    const uid = await player('p');
    const boss = await owner();
    const make = () => createCoupon(ctx, boss, { maxClaims: 5, expiresAt: now.getTime() + DAY });
    const stopped = await make();
    await stopCoupon(ctx, boss, { code: stopped.code });
    await assert.rejects(claimCoupon(ctx, uid, { code: stopped.code }), reason('expired'));
    const old = await make();
    later(DAY);
    await assert.rejects(claimCoupon(ctx, uid, { code: old.code }), reason('expired'));
    for (const code of [undefined, {}, '', '../users/x', 'ABCDEFGH', 'A'.repeat(1e4), old.code + '2', 'x']) {
      await assert.rejects(claimCoupon(ctx, uid, { code }), reason('unknown_coupon'));
    }
    await claimCoupon(ctx, uid, { code: (await make()).code });
    await assert.rejects(claimCoupon(ctx, uid, { code: 'ABCDEFGH' }), reason('rate_limit'));
  });
  test('a coupon is not used up by someone who already has Pro', async () => {
    const { code } = await coupon();
    const uid = await player('p');
    await applyPurchase(ctx, subscription(30), uid);
    await assert.rejects(claimCoupon(ctx, uid, { code }), reason('already_pro'));
    later(31 * DAY);
    assert.equal((await claimCoupon(ctx, uid, { code })).plan, 'pro');
  });
  test('a subscription and a coupon do not cut each other short', async () => {
    const { code } = await coupon();
    const uid = await player('p');
    await endTrial(uid);
    const end = (await claimCoupon(ctx, uid, { code })).couponEndsAt;
    const bought = subscription(30);
    assert.equal((await applyPurchase(ctx, bought, uid)).expiresAt, bought.expiresAt.getTime());
    const over = await applyPurchase(ctx, { ...bought, expiresAt: null });
    assert.deepEqual([over.plan, over.expiresAt], ['pro', end]);
    later(14 * DAY);
    assert.equal((await applyPurchase(ctx, { ...bought, expiresAt: null })).plan, 'free');
  });
  test('only the owner can make, see or stop coupons, within limits', async () => {
    const { code } = await coupon({ note: ' Launch ' });
    const uid = await player('p');
    for (const act of [createCoupon, listCoupons, stopCoupon]) {
      await assert.rejects(act(ctx, uid, { code, maxClaims: 1, expiresAt: now.getTime() + DAY }), status('permission-denied'));
    }
    const { uid: boss } = await signIn('owner@example.com');
    const [c] = (await listCoupons(ctx, boss)).coupons;
    assert.deepEqual(c, { code, note: 'Launch', days: 14, claims: 0, maxClaims: 5,
      expiresAt: now.getTime() + 60 * DAY, stopped: false });
    const ok = { maxClaims: 1, expiresAt: now.getTime() + DAY };
    for (const bad of [{ maxClaims: 0 }, { maxClaims: 1.5 }, { maxClaims: 10001 }, { maxClaims: '5' },
      { expiresAt: now.getTime() }, { expiresAt: now.getTime() + 400 * DAY }, { expiresAt: null }, { note: 'x'.repeat(61) }]) {
      await assert.rejects(createCoupon(ctx, boss, { ...ok, ...bad }), status('invalid-argument'), JSON.stringify(bad));
    }
  });
});

describe('player search', () => {
  const find = async (uid, query) =>
    (await searchPlayers(ctx, uid, { query })).players.map((p) => p.name).sort();
  const named = async (name, handle) => {
    const uid = await player(handle);
    await db.doc(`users/${uid}`).update({ name, handle: `@${handle}` });
    return uid;
  };

  test('finds players by the start of any word in their name or username', async () => {
    const me = await named('Ali Khan', 'ali.k');
    await named('muhammad taqi', 'mtribnereza');
    await named('Muhammad Hasnain', 'hasnain.wasaya');
    await named('Zoë Al-Hassan', 'zoe');
    for (const [query, names] of [
      ['muhammad', ['Muhammad Hasnain', 'muhammad taqi']], ['MUHAMMAD T', ['muhammad taqi']],
      ['taqi muh', ['muhammad taqi']], ['@mtrib', ['muhammad taqi']], ['wasaya', ['Muhammad Hasnain']],
      ['hasnainwas', ['Muhammad Hasnain']], ['@hasnain.wasaya', ['Muhammad Hasnain']], ['zoe', ['Zoë Al-Hassan']],
      ['has', ['Muhammad Hasnain', 'Zoë Al-Hassan']],
      ['ali', []], ['m', []], ['  @ ', []], ['nobody', []],
    ]) assert.deepEqual(await find(me, query), names, query);
    await assert.rejects(find(me, 'x'.repeat(101)), status('invalid-argument'));
    await assert.rejects(find(me, { a: 1 }), status('invalid-argument'));
  });
  test('shows no email, age, gender or bio', async () => {
    const me = await player('me');
    await player('ali');
    const [found] = (await searchPlayers(ctx, me, { query: 'ali' })).players;
    assert.deepEqual(Object.keys(found).sort(), ['avatarColor', 'badge', 'city', 'games', 'handle',
      'initials', 'isPro', 'level', 'name', 'tier', 'uid']);
    assert.equal(found.isPro, false);
  });
  test('follows new names and deleted accounts, and hides who blocked me', async () => {
    const me = await player('me');
    const ali = await named('Ali Khan', 'ali');
    assert.deepEqual(await find(me, 'ali'), ['Ali Khan']);
    await db.doc(`users/${ali}`).update({ name: 'Omar Khan', handle: '@omar' });
    await indexPlayer(ctx, ali);
    assert.deepEqual([await find(me, 'ali'), await find(me, 'omar')], [[], ['Omar Khan']]);
    await db.doc('devices/d').set({ uid: ali, blocked: [me] });
    assert.deepEqual(await find(me, 'omar'), []);
    await db.doc('devices/d').delete();
    await db.doc(`photos/${ali}`).set({ jpeg: Buffer.from('x') });
    await deleteAccount(ctx, ali);
    assert.equal(await count('photos'), 0);
    await indexPlayer(ctx, ali); // arrives late
    assert.equal(await count('directory'), 1);
    assert.deepEqual(await find(me, 'omar'), []);
  });
  test('is limited', async () => {
    const me = await player('me');
    await db.doc(`rateLimits/${sha256(`players:${me}`)}`).set({ count: 200, expiresAt: new Date(now.getTime() + 1e6) });
    await assert.rejects(find(me, 'ali'), reason('rate_limit'));
  });
});

test('an App Store code shows an end date, not a renewal', async () => {
  const uid = await player('p');
  const t = { platform: 'ios', id: 'o', productId: 'padel_pro_monthly', revoked: false, current: false,
    expiresAt: new Date(now.getTime() + 14 * DAY), offerCode: true };
  assert.equal((await applyPurchase(ctx, t, uid)).autoRenews, false);
  await applyPurchase(ctx, { ...t, autoRenews: true }); // Apple says it does renew
  assert.equal((await applyPurchase(ctx, t, uid)).autoRenews, true);
});

test('deleting an account removes its data, and the trial does not restart', async () => {
  const uid = await player('gone');
  const friend = await player('friend');
  const trial = (await db.doc(`entitlements/${uid}`).get()).data().trialEndsAt.toMillis();
  await createGame(ctx, uid, game('mine'));
  await createGame(ctx, friend, game('theirs'));
  await requestToJoin(ctx, uid, { gameId: 'theirs' });
  await db.doc('games/theirs').update({ playerIds: ['me', uid], spots: 2, playerSnapshots: { [uid]: profile('gone') }, positions: { me: 1, [uid]: 0 } });
  await db.collection('games/mine/messages').add({ fromUid: friend, text: 'x' });
  await db.collection('games/theirs/messages').add({ fromUid: uid, text: 'x' });
  await befriend(uid, friend);
  await startChat(ctx, uid, { otherUid: friend });
  const dm = `dms/${[uid, friend].sort().join('__')}/messages`;
  await db.collection(dm).add({ fromUid: uid, text: 'x' });
  await db.collection(dm).add({ fromUid: friend, text: 'keep' });
  await applyPurchase(ctx, { platform: 'ios', id: 't', productId: 'padel_pro_monthly', expiresAt: new Date(now.getTime() + DAY) }, uid);

  await deleteAccount(ctx, uid);

  assert.equal((await db.doc('games/mine').get()).exists, false);
  assert.equal(await count('games/mine/messages'), 0);
  const g = (await db.doc('games/theirs').get()).data();
  assert.deepEqual([g.playerIds, g.spots, g.playerSnapshots, g.positions], [['me'], 3, {}, { me: 1 }]);
  for (const path of ['games/theirs/requests', 'games/theirs/messages', `users/${friend}/friends`, `users/${uid}/usage`]) {
    assert.equal(await count(path), 0, path);
  }
  assert.equal(await count(dm), 1);
  assert.equal((await db.collection('purchases').get()).docs[0].data().uid, null);
  for (const path of [`users/${uid}`, `entitlements/${uid}`, `accounts/${sha256('gone@example.com')}`]) {
    assert.equal((await db.doc(path).get()).exists, false, path);
  }

  later(5 * DAY);
  const again = await signIn('gone@example.com');
  assert.notEqual(again.uid, uid);
  assert.equal(again.profile, null);
  assert.equal((await db.doc(`entitlements/${again.uid}`).get()).data().trialEndsAt.toMillis(), trial);
});

describe('auto-approve', () => {
  test('players join at once until the game is full, and it counts as played', async () => {
    const people = [];
    for (const n of ['h', 'a', 'b', 'c', 'd']) people.push(await player(n));
    const [h, ...rest] = people;
    await createGame(ctx, h, { ...game('g'), autoApprove: true, startsAt: now.getTime() + 3600e3 });
    // All at the same moment, for three open places.
    const results = await Promise.allSettled(rest.map((u) => requestToJoin(ctx, u, { gameId: 'g' })));
    const inside = rest.filter((_, i) => results[i].status === 'fulfilled');
    assert.equal(inside.length, 3);
    assert.ok(results.every((r) => r.status === 'rejected' || r.value === 'approved'));
    const g = (await db.doc('games/g').get()).data();
    assert.deepEqual([g.spots, [...g.playerIds].sort()], [0, ['me', ...inside].sort()]);
    assert.deepEqual(Object.keys(g.playerSnapshots).sort(), [...inside].sort());
    assert.ok(Object.values(g.playerSnapshots).every((p) => !('email' in p)));
    later(DAY);
    assert.equal(await countFinishedGames(ctx), 1);
    assert.equal((await db.doc(`stats/${inside[0]}`).get()).data().games, 1);
  });

  test('off, the host decides; either way, nobody joins or asks after the start', async () => {
    const [h, a, b] = [await player('h'), await player('a'), await player('b')];
    const startsAt = now.getTime() + 3600e3;
    await createGame(ctx, h, { ...game('manual'), startsAt });
    await createGame(ctx, h, { ...game('auto'), autoApprove: true, startsAt });
    assert.equal(await requestToJoin(ctx, a, { gameId: 'manual' }), 'pending');
    assert.deepEqual((await db.doc('games/manual').get()).data().playerIds, ['me']);
    later(2 * 3600e3);
    await assert.rejects(requestToJoin(ctx, a, { gameId: 'auto' }), status('failed-precondition'));
    await assert.rejects(requestToJoin(ctx, b, { gameId: 'manual' }), status('failed-precondition'));
    assert.equal((await db.doc(`games/manual/requests/${b}`).get()).exists, false);
  });
});

describe('games played', () => {
  const HOUR = 3600e3;
  const host = async (id, uid, extra) =>
    createGame(ctx, uid, { ...game(id), startsAt: now.getTime() + HOUR, ...extra });
  const join = async (id, uid, answer = 'approved') => {
    await requestToJoin(ctx, uid, { gameId: id });
    await db.doc(`games/${id}/requests/${uid}`).update({ status: answer });
    if (answer !== 'approved') return;
    const g = (await db.doc(`games/${id}`).get()).data();
    await db.doc(`games/${id}`).update({ playerIds: [...g.playerIds, uid], spots: g.spots - 1 });
  };
  const played = async (uid) => (await db.doc(`stats/${uid}`).get()).data()?.games ?? 0;

  test('a finished game counts once for the host and each approved player', async () => {
    const [a, b, c] = [await player('a'), await player('b'), await player('c')];
    await host('g1', a);
    await join('g1', b);
    await join('g1', c, 'declined');
    later(2 * HOUR); // the 90 minute game has started but isn't over
    assert.equal(await countFinishedGames(ctx), 0);
    later(HOUR);
    await Promise.all([countFinishedGames(ctx), countFinishedGames(ctx)]);
    assert.equal(await countFinishedGames(ctx), 0);
    assert.deepEqual([await played(a), await played(b), await played(c)], [1, 1, 0]);

    // Other players see the server's number, whatever the profile says.
    await db.doc(`users/${a}`).update({ games: 999, wins: 999 });
    await host('g2', a);
    const { hostSnapshot } = (await db.doc('games/g2').get()).data();
    assert.deepEqual([hostSnapshot.games, hostSnapshot.wins], [1, 0]);
  });

  test('games with nobody else, cancelled, or without a start time do not count', async () => {
    const [a, b] = [await player('a'), await player('b')];
    await host('alone', a);
    await host('added', a); // the host's app lists a player who never asked
    await db.doc('games/added').update({ playerIds: ['me', b] });
    await host('cancelled', a);
    await join('cancelled', b);
    await db.doc('games/cancelled').delete();
    await createGame(ctx, a, game('old-app'));
    await join('old-app', b);
    later(DAY);
    assert.equal(await countFinishedGames(ctx), 0);
    assert.deepEqual([await played(a), await played(b)], [0, 0]);
  });

  test('games cannot start in the past or far ahead; deleting an account removes its count', async () => {
    const a = await player('a');
    for (const ms of [-HOUR, 31 * DAY]) {
      await assert.rejects(host('g1', a, { startsAt: now.getTime() + ms }), status('invalid-argument'));
    }
    await db.doc(`stats/${a}`).set({ games: 3 });
    await deleteAccount(ctx, a);
    assert.equal((await db.doc(`stats/${a}`).get()).exists, false);
  });
});

describe('invites to a game', () => {
  let host; let ali; let sara;
  const data = async (path) => (await db.doc(path).get()).data();
  const befriend = (a, b, s = 'friends') => db.doc(`users/${a}/friends/${b}`).set({ status: s, otherUid: b });
  const invite = (friendUid, slot = 2) => inviteToGame(ctx, host, { gameId: 'g', friendUid, slot });
  beforeEach(async () => {
    [host, ali, sara] = [await player('host'), await player('ali'), await player('sara')];
    await befriend(ali, host);
    await befriend(sara, host);
    await createGame(ctx, host, { ...game('g'), startsAt: now.getTime() + 3600e3 });
  });

  test('accepting takes the place the host picked, without asking again', async () => {
    await invite(ali, 3);
    assert.equal((await data(`games/g/requests/${ali}`)).status, 'invited');
    assert.deepEqual((await data('games/g')).playerIds, ['me']);
    assert.equal(await requestToJoin(ctx, ali, { gameId: 'g' }), 'approved');
    const g = await data('games/g');
    assert.deepEqual([g.playerIds, g.spots, g.positions], [['me', ali], 2, { me: 0, [ali]: 3 }]);
    assert.equal(g.playerSnapshots[ali].name, 'ali');
  });
  test('two friends invited to the same place get one each, and nobody is squeezed in', async () => {
    await invite(ali, 1);
    await invite(sara, 1);
    await Promise.all([ali, sara].map((u) => requestToJoin(ctx, u, { gameId: 'g' })));
    const g = await data('games/g');
    assert.equal(g.spots, 1);
    assert.deepEqual([g.positions[ali], g.positions[sara]].sort(), [1, 2]);

    const omar = await player('omar');
    await befriend(omar, host);
    await invite(omar);
    await db.doc('games/g').update({ spots: 0 });
    await assert.rejects(requestToJoin(ctx, omar, { gameId: 'g' }), status('failed-precondition'));
  });
  test('only the host can invite, and only friends who accepted', async () => {
    await assert.rejects(inviteToGame(ctx, sara, { gameId: 'g', friendUid: ali, slot: 1 }), status('permission-denied'));
    // The host's own list says friends, but the other player never agreed.
    await befriend(host, ali);
    await befriend(ali, host, 'pending_in');
    await assert.rejects(invite(ali), status('failed-precondition'));
    await assert.rejects(invite(sara, 4), status('invalid-argument'));
    await requestToJoin(ctx, sara, { gameId: 'g' });
    await assert.rejects(invite(sara), status('failed-precondition')); // already asked
    later(3600e3);
    await befriend(ali, host);
    await assert.rejects(invite(ali), status('failed-precondition')); // started
  });
  test('can be declined or taken back, but not once they are in', async () => {
    await invite(ali);
    await endInvite(ctx, ali, { gameId: 'g' });
    assert.equal((await data(`games/g/requests/${ali}`)).status, 'declined');
    await invite(ali);
    await assert.rejects(endInvite(ctx, sara, { gameId: 'g', friendUid: ali }), status('permission-denied'));
    await endInvite(ctx, host, { gameId: 'g', friendUid: ali });
    assert.equal(await requestToJoin(ctx, ali, { gameId: 'g' }), 'pending');

    await invite(sara);
    await requestToJoin(ctx, sara, { gameId: 'g' });
    await endInvite(ctx, host, { gameId: 'g', friendUid: sara });
    assert.equal((await data(`games/g/requests/${sara}`)).status, 'approved');
  });
  test('nobody else moves on the court', () => {
    const g = { total: 4, playerIds: ['me', 'a', 'b'], positions: { a: 0, gone: 3 } };
    assert.deepEqual(positionsWith(g, 'new', 3), { a: 0, me: 1, b: 2, new: 3 });
    assert.deepEqual(positionsWith(g, 'new', 0), { a: 0, me: 1, b: 2, new: 3 });
    assert.deepEqual(positionsWith({ total: 2, playerIds: ['me'] }, 'new', 3), { me: 0, new: 1 });
  });
});

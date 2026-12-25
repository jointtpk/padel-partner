// Alerts and push notifications against the Firestore emulator. A project of
// its own, so that the running functions don't add the same alerts.
import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { deleteAccount } from '../src/account.js';
import * as alerts from '../src/alerts.js';
import { forgetDevice, registerDevice } from '../src/push.js';
import { sha256 } from '../src/shared.js';
import { matchChanged, tournament } from '../src/tournaments.js';

const PROJECT = 'demo-alerts';
assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'run with `npm run test:emulator`');
initializeApp({ projectId: PROJECT });
const db = getFirestore();

const HOUR = 3600e3;
const DAY = 24 * HOUR;
let ctx; let sent; let failWith;
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: 'DELETE' });
  sent = [];
  failWith = {};
  ctx = {
    db,
    auth: getAuth(),
    now: new Date('2026-12-23T10:00:00Z'),
    sendEach: async (messages) => {
      sent.push(...messages);
      return { responses: messages.map((m) => (failWith[m.token]
        ? { success: false, error: { code: failWith[m.token] } } : { success: true })) };
    },
  };
  for (const uid of ['host', 'ali', 'sara', 'omar']) {
    await db.doc(`users/${uid}`).set({ name: `Name ${uid}`, initials: 'N', level: 2, avatarColor: 1 });
    await registerDevice(ctx, uid, { token: `phone-${uid}`, platform: 'ios' });
  }
});

const START = Date.parse('2026-12-24T14:00:00Z'); // 7 PM in Pakistan
const game = (over = {}) => ({
  club: 'Padel Up', area: 'DHA', court: 'Court 1', when: 'Tomorrow', time: '7:00 PM', duration: '90 min',
  startsAt: START, hostUid: 'host', playerIds: ['me', 'ali'], ...over,
});
const request = (uid, status) => db.doc(`games/g/requests/${uid}`).set({ userId: uid, status });
const listOf = async (uid) => (await db.collection(`users/${uid}/alerts`).get()).docs.map((d) => d.data());
const kinds = async (uid) => (await listOf(uid)).map((a) => a.kind).sort();
const to = () => sent.map((m) => m.token).sort();
const status = (c) => (e) => e.code === c;

describe('phones', () => {
  test('belong to whoever signed in last, and only they can remove it', async () => {
    await registerDevice(ctx, 'sara', { token: 'phone-ali', platform: 'ios' });
    await forgetDevice(ctx, 'ali', { token: 'phone-ali' });
    const ref = db.doc(`devices/${sha256('phone-ali')}`);
    assert.equal((await ref.get()).data().uid, 'sara');
    await forgetDevice(ctx, 'sara', { token: 'phone-ali' });
    assert.equal((await ref.get()).exists, false);
  });
  test('only the ten most recent are kept', async () => {
    for (let i = 0; i < 12; i++) {
      await registerDevice({ ...ctx, now: new Date(ctx.now.getTime() + i) }, 'ali', { token: `t${i}`, platform: 'android' });
    }
    const mine = (await db.collection('devices').where('uid', '==', 'ali').get()).docs.map((d) => d.data().token);
    assert.equal(mine.length, 10);
    assert.ok(mine.includes('t11') && !mine.includes('t0'));
  });
  test('bad input is refused', async () => {
    for (const bad of [{}, { token: '', platform: 'ios' }, { token: 'x', platform: 'web' },
      { token: 'x', platform: 'ios', blocked: ['a/b'] }, { token: 'x', platform: 'ios', blocked: 'all' }]) {
      await assert.rejects(registerDevice(ctx, 'ali', bad), status('invalid-argument'));
    }
  });
  test('that no longer have the app are forgotten, and other failures are not', async () => {
    failWith = { 'phone-ali': 'messaging/registration-token-not-registered', 'phone-host': 'messaging/internal-error' };
    await alerts.directMessage(ctx, 'ali__host', 'm1', { fromUid: 'sara', text: 'hi' });
    assert.equal((await db.doc(`devices/${sha256('phone-ali')}`).get()).exists, false);
    assert.equal((await db.doc(`devices/${sha256('phone-host')}`).get()).exists, true);
  });
});

describe('messages', () => {
  test('reach everyone else in the game, and nobody who never asked to join', async () => {
    await db.doc('games/g').set(game({ playerIds: ['me', 'ali', 'omar', 'sara'] }));
    await request('ali', 'approved');
    await request('omar', 'approved');
    await alerts.gameMessage(ctx, 'g', 'm1', { fromUid: 'ali', text: 'On\nmy way' });
    assert.deepEqual(to(), ['phone-host', 'phone-omar']);
    assert.deepEqual(sent[0].notification, { title: 'Padel Up', body: 'Name ali: On my way' });
    assert.deepEqual(sent[0].data, { kind: 'gameMessage', gameId: 'g', fromUid: 'ali', title: 'Padel Up' });
    assert.equal(sent[0].android.notification.channelId, 'messages');
    assert.deepEqual(await listOf('host'), []);
  });
  test('sent directly reach the other player, shortened', async () => {
    await alerts.directMessage(ctx, 'ali__host', 'm1', { fromUid: 'host', text: '😀'.repeat(3000) });
    assert.deepEqual(to(), ['phone-ali']);
    assert.equal(sent[0].notification.title, 'Name host');
    assert.equal([...sent[0].notification.body].length, 150);
  });
  test('reach the organiser and the players of a tournament, but not people who only follow it', async () => {
    await db.doc('tournaments/cup').set({
      name: 'Winter Cup', organiserUid: 'host', memberUids: ['host', 'ali', 'sara', 'omar'],
      teams: [{ id: 't1', players: [{ uid: 'ali', name: 'Ali' }, { uid: null, name: 'Guest' }] },
        { id: 't2', players: [{ uid: 'sara', name: 'Sara' }, { uid: 'host', name: 'Host' }] }],
    });
    await alerts.tournamentMessage(ctx, 'cup', 'm1', { fromUid: 'ali', text: 'Which court?' });
    assert.deepEqual(to(), ['phone-host', 'phone-sara']);
    assert.deepEqual(sent[0].notification, { title: 'Winter Cup', body: 'Name ali: Which court?' });
    assert.deepEqual(sent[0].data,
      { kind: 'tournamentMessage', tournamentId: 'cup', fromUid: 'ali', title: 'Winter Cup' });
    await alerts.tournamentMessage(ctx, 'gone', 'm2', { fromUid: 'ali', text: 'hi' });
    assert.equal(sent.length, 2);
  });
  test('sound like the app only on phones that have its sound', async () => {
    await registerDevice(ctx, 'ali', { token: 'phone-ali', platform: 'android', tone: true });
    await db.doc('games/g').set(game());
    await request('ali', 'approved');
    await alerts.gameMessage(ctx, 'g', 'm1', { fromUid: 'sara', text: 'hi' });
    const sounds = Object.fromEntries(sent.map((m) =>
      [m.token, [m.android.notification.channelId, m.android.notification.sound, m.apns.payload.aps.sound]]));
    assert.deepEqual(sounds, {
      'phone-ali': ['messages_tone', 'padel_tone', 'padel_tone.wav'],
      'phone-host': ['messages', undefined, 'default'],
    });
  });
  test("from a blocked player don't reach the phone that blocked them", async () => {
    await registerDevice(ctx, 'ali', { token: 'phone-ali', platform: 'ios', blocked: ['host'] });
    await alerts.directMessage(ctx, 'ali__host', 'm1', { fromUid: 'host', text: 'hi' });
    assert.deepEqual(sent, []);
  });
});

describe('join requests', () => {
  const change = (before, after, eventId = 'e1') => alerts.requestChanged(
    ctx, { gameId: 'g', uid: 'ali', eventId }, before && { status: before }, after && { status: after });
  beforeEach(() => db.doc('games/g').set(game()));

  test('tell the host, and then the player what the host decided', async () => {
    await change(undefined, 'pending');
    const [a] = await listOf('host');
    assert.deepEqual([a.kind, a.title, a.body, a.gameId, a.read],
      ['joinRequest', 'Name ali wants to join', 'Padel Up, Thu, 24 Dec, 7:00 PM', 'g', false]);
    await change('pending', 'approved', 'e2');
    await change('pending', 'declined', 'e3');
    assert.deepEqual(await kinds('ali'), ['joinApproved', 'joinDeclined']);
  });
  test('with auto-approve tell the host who joined', async () => {
    await change(undefined, 'approved');
    assert.deepEqual(await kinds('host'), ['playerJoined']);
    assert.deepEqual(await listOf('ali'), []);
  });
  test('invites tell the player, and then the host what they answered', async () => {
    await change(undefined, 'invited');
    const [a] = await listOf('ali');
    assert.deepEqual([a.kind, a.title, a.body, a.fromUid, a.gameId],
      ['gameInvite', 'Name host invited you to play', 'Padel Up, Thu, 24 Dec, 7:00 PM', 'host', 'g']);
    await change('invited', 'approved', 'e2');
    await change('invited', 'declined', 'e3');
    await change('invited', undefined, 'e4');
    assert.deepEqual(await kinds('host'), ['inviteDeclined', 'playerJoined']);
    assert.equal((await listOf('ali')).length, 1);
  });
  test('add one alert when the same event arrives twice, and none when nothing changed', async () => {
    await change(undefined, 'pending');
    await change(undefined, 'pending');
    await change('pending', 'pending', 'e2');
    await change('pending', undefined, 'e3');
    assert.equal((await listOf('host')).length, 1);
  });
  test('still waiting when the host cancels tell the player', async () => {
    const cancel = (over, eventId) => alerts.requestChanged(ctx, { gameId: 'g', uid: 'ali', eventId },
      { status: 'pending', club: 'Padel Up', hostUid: 'host', startsAt: START, ...over });
    await cancel({ status: 'declined' }, 'e1');
    await cancel({ startsAt: ctx.now.getTime() - 1 }, 'e2');
    await cancel({ startsAt: undefined }, 'e3');
    assert.deepEqual(await listOf('ali'), []);
    await cancel({}, 'e4');
    const [a] = await listOf('ali');
    assert.deepEqual([a.kind, a.body], ['gameCancelled', 'Padel Up, which you asked to join']);
  });
});

describe('games', () => {
  const change = (before, after) => alerts.gameChanged(ctx, { gameId: 'g', eventId: 'e1' }, before, after);
  test('that move tell players and whoever is waiting', async () => {
    await request('ali', 'approved');
    await request('sara', 'pending');
    await request('omar', 'declined');
    await change(game(), game({ time: '8:00 PM', startsAt: START + HOUR }));
    for (const uid of ['ali', 'sara']) {
      assert.equal((await listOf(uid))[0].body, 'Padel Up, Court 1, Thu, 24 Dec, 8:00 PM');
    }
    assert.deepEqual([await kinds('omar'), await kinds('host')], [[], []]);
  });
  test("that change in other ways don't", async () => {
    await request('ali', 'approved');
    await change(undefined, game());
    await change(game(), game({ playerIds: ['me', 'ali', 'sara'], spots: 1, positions: { ali: 1 } }));
    assert.deepEqual(await listOf('ali'), []);
  });
  describe('that a friend hosts', () => {
    const friends = async (a, b, theirs = 'friends') => {
      await db.doc(`users/${a}/friends/${b}`).set({ status: 'friends', otherUid: b });
      await db.doc(`users/${b}/friends/${a}`).set({ status: theirs, otherUid: a });
    };
    const host = (gameId, over = {}) =>
      alerts.gameChanged(ctx, { gameId, eventId: `e-${gameId}` }, undefined, game({ playerIds: ['me'], ...over }));

    test('tell their friends, and nobody who is not one on both sides', async () => {
      await friends('host', 'ali');
      await friends('host', 'sara', 'pending_in');
      await host('g');
      await host('g');
      const [a, ...more] = await listOf('ali');
      assert.deepEqual([a.kind, a.title, a.body, a.gameId, a.fromUid, more.length],
        ['gameHosted', 'Name host is hosting a game', 'Padel Up, Thu, 24 Dec, 7:00 PM', 'g', 'host', 0]);
      assert.deepEqual([await listOf('sara'), await listOf('omar'), await listOf('host')], [[], [], []]);
    });
    test('make way for an invite, whichever comes first', async () => {
      await friends('host', 'ali');
      await db.doc('games/g').set(game({ playerIds: ['me'] }));
      await host('g');
      await request('ali', 'invited');
      await alerts.requestChanged(ctx, { gameId: 'g', uid: 'ali', eventId: 'e1' }, undefined, { status: 'invited' });
      assert.deepEqual(await kinds('ali'), ['gameInvite']);
      await host('g');
      assert.deepEqual(await kinds('ali'), ['gameInvite']);
    });
    test('are no longer listed once cancelled', async () => {
      await friends('host', 'ali');
      await host('g');
      await alerts.gameChanged(ctx, { gameId: 'g', eventId: 'e2' }, game({ playerIds: ['me'] }), undefined);
      assert.deepEqual(await listOf('ali'), []);
    });
    test('tell nobody without a start time ahead', async () => {
      await friends('host', 'ali');
      await host('g1', { startsAt: undefined });
      await host('g2', { startsAt: ctx.now.getTime() - 1 });
      assert.deepEqual(await listOf('ali'), []);
    });
    test('add at most 3 a day from one host and 5 to one player', async () => {
      for (const uid of ['host', 'omar', 'sara']) {
        await friends(uid, 'ali');
        for (let i = 0; i < 4; i++) await host(`${uid}${i}`, { hostUid: uid });
        assert.equal((await listOf('ali')).length, { host: 3, omar: 5, sara: 5 }[uid]);
      }
    });
  });
  test('that are cancelled tell the players who asked to join, unless already over', async () => {
    await db.doc('users/ali/usage/2026-12').set({ joins: ['g'] });
    const cancelled = game({ playerIds: ['me', 'ali', 'sara'] }); // sara never asked
    await change({ ...cancelled, startsAt: ctx.now.getTime() - 1 });
    await change({ ...cancelled, startsAt: undefined });
    assert.deepEqual(await listOf('ali'), []);
    await change(cancelled);
    assert.deepEqual(await kinds('ali'), ['gameCancelled']);
    assert.deepEqual(await listOf('sara'), []);
  });
  test('send one reminder within the hour before they start', async () => {
    await db.doc('games/g').set(game());
    await request('ali', 'approved');
    await db.doc('games/alone').set(game({ playerIds: ['me'], hostUid: 'omar' }));
    for (const minutes of [70, 58, 48, -1]) {
      await alerts.remindPlayers({ ...ctx, now: new Date(START - minutes * 60e3) });
      assert.equal((await listOf('ali')).length, minutes === 70 ? 0 : 1);
    }
    assert.equal((await listOf('host'))[0].title, 'Your game starts at 7:00 PM');
    assert.deepEqual(await listOf('omar'), []);
  });
});

describe('friends', () => {
  const change = (before, after, eventId = 'e1') => alerts.friendChanged(
    ctx, { uid: 'ali', otherUid: 'sara', eventId }, before && { status: before }, after && { status: after });
  test('asking and accepting each tell the other player', async () => {
    await change(undefined, 'pending_in');
    await change('pending_out', 'friends', 'e2');
    assert.deepEqual(await kinds('ali'), ['friendAccepted', 'friendRequest']);
  });
  test("my own half of it doesn't tell me", async () => {
    await change(undefined, 'pending_out');
    await change('pending_in', 'friends', 'e2');
    await change('friends', undefined, 'e3');
    assert.deepEqual(await listOf('ali'), []);
  });
  test("asking again and again doesn't", async () => {
    for (let i = 0; i < 6; i++) await change(undefined, 'pending_in', `e${i}`);
    assert.equal((await listOf('ali')).length, 3);
  });
});

describe('tournaments', () => {
  const act = (uid, action, data = {}) => tournament(ctx, uid, { action, id: 'cup', ...data });
  const details = (over = {}) => ({
    name: 'Winter Cup', club: 'Padel Up', area: 'DHA', description: '', format: 'knockout', maxTeams: 8,
    registration: 'open', startsOn: '2027-01-02', endsOn: '2027-01-03', registerBy: '2026-12-30',
    dayStart: '10:00', dayEnd: '22:00', courts: 1, matchMinutes: 60,
    scoring: { bestOf: 1, setTo: 6, deuce: 'golden', decider: 'set' }, ...over,
  });
  const friends = (a, b) => db.doc(`users/${a}/friends/${b}`).set({ status: 'friends', otherUid: b });
  beforeEach(async () => {
    await act('host', 'save', { details: details() });
    await friends('ali', 'sara');
    await friends('host', 'omar');
  });

  test('from the invite to the final', async () => {
    await act('host', 'invite', { uids: ['omar'] });
    await act('host', 'invite', { uids: ['omar'] });
    assert.deepEqual(await kinds('omar'), ['tournamentInvite']);

    await act('ali', 'enter', { partnerUid: 'sara' });
    assert.deepEqual(await kinds('sara'), ['tournamentEntered']);
    assert.equal((await listOf('host'))[0].body, 'Name ali and Name sara entered Winter Cup');

    await act('host', 'addTeam', { names: ['A', 'B'] });
    await act('host', 'addTeam', { names: ['C', 'D'] });
    await act('host', 'save', { details: details({ description: 'Bring water' }) });
    assert.deepEqual(await kinds('sara'), ['tournamentEntered']);
    await act('host', 'save', { details: details({ dayStart: '11:00' }) });
    await act('host', 'makeDraw');
    assert.deepEqual(await kinds('ali'), ['tournamentChanged', 'tournamentDraw']);

    const matches = async () => (await db.collection('tournaments/cup/matches').get()).docs.map((d) => d.data());
    const first = (await matches()).find((m) => m.round === 1);
    const { teams } = (await db.doc('tournaments/cup').get()).data();
    const mine = teams.find((t) => t.players[0].uid === 'ali').id;
    await act('host', 'finishMatch', { matchId: first.id, kind: 'walkover', winner: first.b === mine ? 'b' : 'a' });
    const next = (await listOf('ali')).find((a) => a.kind === 'tournamentMatch');
    assert.match(next.body, / against .*\. Court 1, Sat, 2 Jan, 12:00 PM$/);

    const final = (await matches()).find((m) => m.round === 2);
    await act('host', 'finishMatch', { matchId: final.id, kind: 'walkover', winner: final.a === mine ? 'a' : 'b' });
    assert.equal((await listOf('sara')).find((a) => a.kind === 'tournamentFinished').body, 'Name ali and Name sara won');
    assert.deepEqual((await kinds('host')), ['tournamentNewTeam']); // not about their own actions
  });
  test('a match that moves tells both teams', async () => {
    await act('ali', 'enter', { partnerUid: 'sara' });
    await act('host', 'addTeam', { names: ['A', 'B'] });
    await act('host', 'addTeam', { names: ['C', 'D'] });
    await act('host', 'addTeam', { names: ['E', 'F'] });
    await act('host', 'makeDraw');
    const { teams } = (await db.doc('tournaments/cup').get()).data();
    const mine = teams.find((t) => t.players[0].uid === 'ali').id;
    const all = (await db.collection('tournaments/cup/matches').get()).docs.map((d) => d.data());
    const m = all.find((x) => [x.a, x.b].includes(mine));
    const change = (after) => matchChanged(ctx, 'cup', m, after);
    await change({ ...m, points: 'a', live: true });
    await change(undefined);
    await matchChanged(ctx, 'cup', undefined, m);
    await matchChanged(ctx, 'cup', all.find((x) => !x.a), { ...all.find((x) => !x.a), court: 2 });
    assert.deepEqual(await kinds('ali'), ['tournamentDraw']);
    await change({ ...m, court: 2 });
    for (const uid of ['ali', 'sara']) {
      const a = (await listOf(uid)).find((x) => x.kind === 'tournamentMatch');
      assert.equal(a.title, 'Your match in Winter Cup has moved');
      assert.match(a.body, / against .*\. Court 2, Sat, 2 Jan, /);
    }
    assert.ok(!(await kinds('host')).includes('tournamentMatch'));
  });
  test('withdrawing, being removed and cancelling', async () => {
    const team = async () => (await db.doc('tournaments/cup').get()).data().teams[0].id;
    await act('ali', 'enter', { partnerUid: 'sara' });
    await act('ali', 'removeTeam', { teamId: await team() });
    assert.deepEqual(await kinds('sara'), ['tournamentEntered', 'tournamentTeamOut']);
    assert.deepEqual(await kinds('host'), ['tournamentNewTeam', 'tournamentTeamOut']);
    await act('ali', 'enter', { partnerUid: 'sara' });
    await act('host', 'cancel');
    await act('host', 'cancel');
    assert.deepEqual(await kinds('ali'), ['tournamentCancelled']);
  });
  test('go through even if the alert fails', async () => {
    let transactions = 0;
    const broken = { ...ctx, db: new Proxy(db, { get: (t, k) => {
      if (k === 'runTransaction' && transactions++ > 0) return async () => { throw new Error('down'); };
      return typeof t[k] === 'function' ? t[k].bind(t) : t[k];
    } }) };
    await tournament(broken, 'ali', { action: 'enter', id: 'cup', partnerName: 'Guest' });
    assert.equal((await db.doc('tournaments/cup').get()).data().teams.length, 1);
    assert.deepEqual(await listOf('host'), []);
  });
});

test('an alert is pushed with what the app needs to open it', async () => {
  await alerts.pushAlert(ctx, 'ali', 'a1', {
    kind: 'gameReminder', title: 'Soon', body: 'Padel Up', fromUid: null, gameId: 'g', tournamentId: null });
  assert.deepEqual(sent[0].data, { kind: 'gameReminder', alertId: 'a1', gameId: 'g', title: 'Soon' });
  assert.deepEqual([sent[0].android.notification.channelId, sent[0].android.ttl], ['games', HOUR]);
});

test('an invite replaces "is hosting a game" on the phone', async () => {
  for (const kind of ['gameHosted', 'gameInvite', 'gameChanged']) {
    await alerts.pushAlert(ctx, 'ali', kind, { kind, title: 'T', body: 'B', fromUid: 'host', gameId: 'g', tournamentId: null });
  }
  assert.deepEqual(sent.map((m) => [m.android.notification.channelId, m.android.notification.tag]),
    [['friends', 'game_g'], ['games', 'game_g'], ['games', 'changed_g']]);
});

test('deleting an account removes its phones, its alerts and alerts about it', async () => {
  await alerts.friendChanged(ctx, { uid: 'ali', otherUid: 'sara', eventId: 'e1' }, undefined, { status: 'pending_in' });
  await alerts.friendChanged(ctx, { uid: 'sara', otherUid: 'host', eventId: 'e2' }, undefined, { status: 'pending_in' });
  await deleteAccount({ ...ctx, auth: { deleteUser: async () => {} } }, 'sara');
  assert.deepEqual([await listOf('ali'), await listOf('sara')], [[], []]);
  assert.equal((await db.collection('devices').where('uid', '==', 'sara').get()).size, 0);
  // Something that arrives afterwards leaves nothing behind.
  await alerts.friendChanged(ctx, { uid: 'sara', otherUid: 'omar', eventId: 'e3' }, undefined, { status: 'pending_in' });
  assert.deepEqual(await listOf('sara'), []);
});

test("alerts that race with the sender's account deletion never keep their id", async () => {
  await db.doc('users/ali/usage/2026-12').set({ joins: ['g'] });
  const cancel = (eventId) => alerts.gameChanged(ctx, { gameId: 'g', eventId }, game());
  const befriend = (eventId) => alerts.friendChanged(
    ctx, { uid: 'ali', otherUid: 'host', eventId }, { status: 'pending_out' }, { status: 'friends' });
  // Some land before the profile is gone, some during the clean-up, some after.
  const deleting = deleteAccount({ ...ctx, auth: { deleteUser: async () => {} } }, 'host');
  const racing = [];
  for (let i = 0; i < 40; i++) {
    racing.push(cancel(`c${i}`), befriend(`f${i}`));
    await new Promise((r) => { setTimeout(r, 5); });
  }
  await Promise.all([deleting, ...racing]);
  await cancel('last');
  await befriend('last');
  const left = await listOf('ali');
  assert.deepEqual(left.filter((a) => a.fromUid !== null), []);
  assert.ok(left.length > 0 && left.every((a) => a.kind === 'gameCancelled'));
});

test("deleting an account while waiting for a host doesn't say that the game is cancelled", async () => {
  const waiting = { userId: 'ali', status: 'pending', club: 'Padel Up', hostUid: 'host', startsAt: START };
  await db.doc('games/g').set(game({ playerIds: ['me'] }));
  await db.doc('games/g/requests/ali').set(waiting);
  let told;
  // Reacts to the removed request at once, as the running functions may.
  const watched = new Proxy(db, { get: (t, k) => {
    if (k === 'recursiveDelete') {
      return async (ref) => {
        await t.recursiveDelete(ref);
        if (ref.path !== 'games/g/requests/ali') return;
        await alerts.requestChanged(ctx, { gameId: 'g', uid: 'ali', eventId: 'e1' }, waiting, undefined);
        told = await kinds('ali');
      };
    }
    return typeof t[k] === 'function' ? t[k].bind(t) : t[k];
  } });
  await deleteAccount({ ...ctx, db: watched, auth: { deleteUser: async () => {} } }, 'ali');
  assert.deepEqual(told, []);
  assert.equal((await db.doc('games/g/requests/ali').get()).exists, false);
});

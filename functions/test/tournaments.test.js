// Tournaments against the Firestore emulator.
import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { deleteAccount } from '../src/account.js';
import { tournament } from '../src/tournaments.js';

// A project of its own, so that the running functions don't work on the same
// data. They fall behind a whole tournament, and then lock what a test clears.
const PROJECT = 'demo-tournaments';
assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'run with `npm run test:emulator`');
initializeApp({ projectId: PROJECT });
const db = getFirestore();

const DAY = 86400e3;
let ctx;
beforeEach(async () => {
  const cleared = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: 'DELETE' });
  assert.ok(cleared.ok, 'the last test is still in the database');
  ctx = { db, auth: getAuth(), now: new Date('2026-12-23T10:00:00Z') };
  await player('boss', { proExpiresAt: new Date(ctx.now.getTime() + 30 * DAY) });
});

async function player(uid, entitlement = {}) {
  await db.doc(`users/${uid}`).set({ name: `Name ${uid}`, initials: 'N', level: 2, avatarColor: 1 });
  await db.doc(`entitlements/${uid}`).set(entitlement);
  return uid;
}
const friends = (a, b) => Promise.all([[a, b], [b, a]].map(([x, y]) =>
  db.doc(`users/${x}/friends/${y}`).set({ status: 'friends', otherUid: y })));
const details = (over = {}) => ({
  name: 'Winter Cup', club: 'Padel Up', area: 'DHA', description: '', format: 'knockout', maxTeams: 8,
  registration: 'open', startsOn: '2027-01-02', endsOn: '2027-01-03', registerBy: '2026-12-30',
  dayStart: '10:00', dayEnd: '22:00', courts: 2, matchMinutes: 60,
  scoring: { bestOf: 1, setTo: 6, deuce: 'golden', decider: 'set' }, ...over,
});
const act = (uid, action, data = {}) => tournament(ctx, uid, { action, id: 'cup', ...data });
const create = (over) => act('boss', 'save', { details: details(over) });
const read = async (path = 'tournaments/cup') => (await db.doc(path).get()).data();
const matchesOf = async () => (await db.collection('tournaments/cup/matches').get()).docs.map((d) => d.data());
const addTeams = async (n) => {
  for (let i = 0; i < n; i++) await act('boss', 'addTeam', { names: [`A${i}`, `B${i}`] });
};
const status = (c) => (e) => e.code === c;
const reason = (r) => (e) => e.details?.reason === r;
const LOVE = 'aaaa'.repeat(6);

describe('the web scoreboard', () => {
  test('only the organiser puts it on the web, and it can come off again', async () => {
    await create();
    assert.equal((await read()).webScores, undefined);
    await player('other');
    await assert.rejects(act('other', 'setWebScores', { on: true }), status('permission-denied'));
    await assert.rejects(act('boss', 'setWebScores', { on: 'yes' }), status('invalid-argument'));
    await act('boss', 'setWebScores', { on: true });
    await act('boss', 'save', { details: details({ name: 'New name' }) }); // editing keeps it
    assert.equal((await read()).webScores, true);
    await act('boss', 'setWebScores', { on: false });
    assert.equal((await read()).webScores, false);
  });
});

describe('creating', () => {
  test('is open to everyone until the owner says it needs Pro', async () => {
    await player('free');
    await act('free', 'save', { details: details() });
    const t = await read();
    assert.deepEqual([t.organiserUid, t.organiser.isPro], ['free', false]);
    // Whoever started before the change can finish.
    await db.doc('config/app').set({ tournamentsNeedPro: true });
    await act('free', 'save', { details: details({ name: 'New name' }) });
    await assert.rejects(act('free', 'save', { id: 'cup2', details: details() }), reason('needs_pro'));
  });
  test('can need Pro, checked on the server; the trial is not Pro', async () => {
    await db.doc('config/app').set({ tournamentsNeedPro: true });
    await player('free');
    await player('trial', { trialEndsAt: new Date(ctx.now.getTime() + DAY) });
    await player('lapsed', { proExpiresAt: new Date(ctx.now.getTime() - 1) });
    for (const uid of ['free', 'trial', 'lapsed']) {
      await assert.rejects(act(uid, 'save', { details: details() }), reason('needs_pro'));
    }
    await create();
    const t = await read();
    assert.equal(t.organiserUid, 'boss');
    assert.equal(t.status, 'registration');
    assert.equal(t.registrationEndsAt.toDate().toISOString(), '2026-12-30T19:00:00.000Z');
  });
  test('only known, sensible values are kept', async () => {
    await create({ status: 'live', organiserUid: 'x', champion: 'me' });
    const t = await read();
    assert.deepEqual([t.status, t.organiserUid, t.champion], ['registration', 'boss', null]);
    for (const bad of [{ name: ' ' }, { format: 'constructor' }, { maxTeams: 33 }, { maxTeams: 2.5 },
      { format: 'league', maxTeams: 13 }, { format: 'groups', maxTeams: 5 }, { startsOn: '2027-02-30' },
      { endsOn: '2027-01-01' }, { registerBy: '2027-01-03' }, { registerBy: '2026-12-22' },
      { startsOn: '2026-12-22', registerBy: '2026-12-22' }, { courts: 0 }, { dayStart: '25:00' },
      { dayStart: '21:30' }, { scoring: { bestOf: 5 } }, { registration: 'secret' }]) {
      await assert.rejects(act('boss', 'save', { id: 'bad', details: details(bad) }), status('invalid-argument'), JSON.stringify(bad));
    }
  });
  test('only the organiser can change it, even after Pro ends, and not after the draw', async () => {
    await create();
    await player('other', { proExpiresAt: new Date(ctx.now.getTime() + DAY) });
    await assert.rejects(act('other', 'save', { details: details() }), status('permission-denied'));
    await db.doc('entitlements/boss').set({});
    await create({ name: 'New name' });
    assert.equal((await read()).name, 'New name');
    await addTeams(3);
    await assert.rejects(create({ maxTeams: 2 }), status('failed-precondition'));
    await act('boss', 'makeDraw');
    await assert.rejects(create(), status('failed-precondition'));
    for (const action of ['makeDraw', 'undoDraw', 'cancel', 'addTeam', 'finishMatch', 'reopenMatch', 'invite']) {
      await assert.rejects(act('other', action, { names: ['a', 'b'], matchId: 'k1_0', uids: ['x'] }), status('permission-denied'), action);
    }
  });
});

describe('registration', () => {
  test('open: enter with a friend or a named partner, once each, without Pro', async () => {
    await create({ maxTeams: 3 });
    for (const p of ['p1', 'p2', 'p3', 'p4', 'p5']) await player(p);
    await friends('p1', 'p2');
    await assert.rejects(act('p1', 'enter', { partnerUid: 'p3' }), status('failed-precondition'));
    await assert.rejects(act('p1', 'enter', {}), status('invalid-argument'));
    await act('p1', 'enter', { partnerUid: 'p2' });
    await assert.rejects(act('p1', 'enter', { partnerName: 'Zed' }), status('failed-precondition'));
    await assert.rejects(act('p2', 'enter', { partnerName: 'Zed' }), status('failed-precondition'));
    await act('p3', 'enter', { partnerName: ' Zed ' });
    const t = await read();
    assert.deepEqual(t.teams[1].players[1], { uid: null, name: 'Zed' });
    assert.equal('email' in t.teams[0].players[0], false);
    assert.deepEqual(t.memberUids, ['boss', 'p1', 'p2', 'p3']);
    // Two at once for the last place.
    const last = await Promise.allSettled(['p4', 'p5'].map((p) => act(p, 'enter', { partnerName: 'X' })));
    assert.equal(last.filter((r) => r.status === 'fulfilled').length, 1);
    assert.equal((await read()).teams.length, 3);
  });
  test('closes at the end of the last day, but the organiser can still add teams', async () => {
    await create();
    await player('p1');
    ctx.now = new Date('2026-12-30T19:00:00Z');
    await assert.rejects(act('p1', 'enter', { partnerName: 'Z' }), status('failed-precondition'));
    await addTeams(1);
  });
  test('invite only: needs an invite or the code', async () => {
    await create({ registration: 'invite' });
    for (const p of ['pal', 'coded', 'stranger']) await player(p);
    await friends('boss', 'pal');
    await assert.rejects(act('stranger', 'enter', { partnerName: 'Z' }), reason('needs_invite'));
    await assert.rejects(act('boss', 'invite', { uids: ['pal', 'stranger'] }), status('failed-precondition'));
    await act('boss', 'invite', { uids: ['pal'] });
    await act('pal', 'enter', { partnerName: 'Z' });
    const { code } = await read('tournaments/cup/private/organiser');
    assert.match(code, /^[A-Z2-9]{8}$/);
    await assert.rejects(act('coded', 'useCode', { code: 'AAAAAAAA' }), status('not-found'));
    const typed = `${code.slice(0, 4)}-${code.slice(4)}`.toLowerCase();
    assert.deepEqual(await act('coded', 'useCode', { code: typed }), { id: 'cup' });
    await act('coded', 'enter', { partnerName: 'Y' });
    assert.equal((await read()).teams.length, 2);
    assert.ok(!JSON.stringify(await read()).includes(code), 'the code is not public');
  });
  test('guessing codes is limited', async () => {
    for (let i = 0; i < 30; i++) await assert.rejects(act('x', 'useCode', { code: 'AAAAAAAA' }), status('not-found'));
    await assert.rejects(act('x', 'useCode', { code: 'AAAAAAAA' }), reason('rate_limit'));
  });
  test('players can withdraw; a team the organiser removes stays out until invited again', async () => {
    await create();
    for (const p of ['p1', 'p2']) await player(p);
    await act('p1', 'enter', { partnerName: 'Z' });
    const [team] = (await read()).teams;
    await assert.rejects(act('p2', 'removeTeam', { teamId: team.id }), status('permission-denied'));
    await act('p1', 'removeTeam', { teamId: team.id });
    await act('p1', 'enter', { partnerName: 'Z' });
    await act('boss', 'removeTeam', { teamId: (await read()).teams[0].id });
    assert.deepEqual((await read()).memberUids, ['boss']);
    await assert.rejects(act('p1', 'enter', { partnerName: 'Z' }), status('permission-denied'));
    const { code } = await read('tournaments/cup/private/organiser');
    await assert.rejects(act('p1', 'useCode', { code }), status('permission-denied'));
    await friends('boss', 'p1');
    await act('boss', 'invite', { uids: ['p1'] });
    await act('p1', 'enter', { partnerName: 'Z' });
  });
});

describe('playing', () => {
  const finish = (matchId, data = { points: LOVE }) => act('boss', 'finishMatch', { matchId, ...data });
  test('knockout: winners move on to a champion, and results can be corrected', async () => {
    await create();
    await addTeams(4);
    await act('boss', 'makeDraw');
    const semi = await read('tournaments/cup/matches/k1_0');
    await assert.rejects(finish('k2_0'), status('failed-precondition')); // teams not known
    await assert.rejects(finish('k1_0', { points: 'aaaa' }), status('failed-precondition'));
    await assert.rejects(finish('k1_0', { sets: [{ a: 6, b: 5 }] }), status('invalid-argument'));
    await finish('k1_0');
    await finish('k1_0', { points: 'bbbb'.repeat(6) }); // a repeat changes nothing
    assert.equal((await read('tournaments/cup/matches/k2_0')).a, semi.a);
    await act('boss', 'reopenMatch', { matchId: 'k1_0' });
    assert.equal((await read('tournaments/cup/matches/k2_0')).a, null);
    assert.equal((await read('tournaments/cup/matches/k1_0')).live, true);
    await finish('k1_0', { sets: [{ a: 3, b: 6 }] });
    assert.equal((await read('tournaments/cup/matches/k2_0')).a, semi.b);
    await finish('k1_1', { kind: 'walkover', winner: 'a' });
    await db.doc('tournaments/cup/matches/k2_0').update({ points: 'a', live: true });
    await assert.rejects(act('boss', 'reopenMatch', { matchId: 'k1_0' }), status('failed-precondition'));
    await finish('k2_0', { kind: 'retired', winner: 'a' });
    const t = await read();
    assert.deepEqual([t.status, t.champion], ['finished', semi.b]);
    await act('boss', 'reopenMatch', { matchId: 'k2_0' });
    assert.deepEqual([(await read()).status, (await read()).champion], ['live', null]);
  });
  test('league: standings follow each result and give a champion', async () => {
    await create({ format: 'league' });
    await addTeams(3);
    await act('boss', 'makeDraw');
    const all = await matchesOf();
    const best = all[0].a;
    for (const m of all) await finish(m.id, { sets: [m.b === best ? { a: 2, b: 6 } : { a: 6, b: 2 }] });
    const t = await read();
    assert.equal(t.champion, best);
    assert.equal(t.standings[0].rows[0].won, 2);
    assert.equal(t.standings[0].rows.reduce((n, r) => n + r.played, 0), 6);
  });
  test('groups: the top two go through once every group match is in', async () => {
    await create({ format: 'groups' });
    await addTeams(6);
    await act('boss', 'makeDraw');
    const groupMatches = (await matchesOf()).filter((m) => m.stage === 'group');
    for (const m of groupMatches.slice(1)) await finish(m.id);
    assert.equal((await read('tournaments/cup/matches/k1_0')).a, null);
    await finish(groupMatches[0].id);
    const t = await read();
    const semi = await read('tournaments/cup/matches/k1_0');
    assert.equal(semi.a, t.standings[0].rows[0].team);
    assert.equal(semi.b, t.standings[1].rows[1].team);
    await finish('k1_0');
    // A group result can no longer change who is in a match that was played.
    await act('boss', 'reopenMatch', { matchId: 'k1_0' });
    await db.doc('tournaments/cup/matches/k1_0').update({ live: true });
    await assert.rejects(act('boss', 'reopenMatch', { matchId: groupMatches[0].id }), status('failed-precondition'));
  });
  test('the draw can be undone until play starts, and says when time is short', async () => {
    await create({ endsOn: '2027-01-02', dayEnd: '12:00', courts: 1 });
    await addTeams(4);
    await assert.rejects(act('boss', 'makeDraw'), reason('no_time'));
    assert.equal((await matchesOf()).length, 0);
    await create();
    await act('boss', 'makeDraw');
    await act('boss', 'undoDraw');
    assert.deepEqual([(await read()).status, (await matchesOf()).length], ['registration', 0]);
    await act('boss', 'makeDraw');
    await db.doc('tournaments/cup/matches/k1_0').update({ live: true });
    await assert.rejects(act('boss', 'undoDraw'), status('failed-precondition'));
  });
  test('a full 32-team tournament can be played to the end', async () => {
    await create({ format: 'groups', maxTeams: 32, courts: 4 });
    await addTeams(32);
    await act('boss', 'makeDraw');
    for (;;) {
      const next = (await matchesOf()).filter((m) => !m.result && m.a && m.b);
      if (!next.length) break;
      for (const m of next) await finish(m.id);
    }
    assert.equal((await read()).status, 'finished');
  });
});

test('deleting an account removes own tournaments and the name from others', async () => {
  await create();
  for (const p of ['p1', 'p2']) await player(p);
  await friends('p1', 'p2');
  await act('p1', 'enter', { partnerUid: 'p2' });
  await deleteAccount(ctx, 'p1');
  const t = await read();
  assert.deepEqual(t.teams[0].players.map((p) => p.name), ['Former player', 'Name p2']);
  assert.ok(!JSON.stringify(t).includes('p1'));
  await deleteAccount(ctx, 'boss');
  assert.equal(await read(), undefined);
  assert.equal((await db.collection('tournamentCodes').get()).size, 0);
});

test('deleting an account clears it from lists of removed players', async () => {
  await create();
  for (const p of ['p1', 'p2']) {
    await player(p);
    await act(p, 'enter', { partnerName: 'Z' });
    await act('boss', 'removeTeam', { teamId: (await read()).teams[0].id });
  }
  await deleteAccount(ctx, 'p1');
  assert.deepEqual((await read('tournaments/cup/private/organiser')).removedUids, ['p2']);
});

test('the chat is for the organiser and whoever is in a team', async () => {
  const chat = async () => (await read()).playerUids;
  await create();
  assert.deepEqual(await chat(), []);
  for (const p of ['p1', 'p2', 'p3']) await player(p);
  await friends('p1', 'p2');
  await act('p1', 'enter', { partnerUid: 'p2' });
  await act('p3', 'enter', { partnerName: 'Z' });
  await addTeams(1);
  assert.deepEqual(await chat(), ['p1', 'p2', 'p3']);
  await act('boss', 'removeTeam', { teamId: (await read()).teams[1].id });
  assert.deepEqual(await chat(), ['p1', 'p2']);
  await assert.rejects(act('p3', 'openChat'), status('permission-denied'));

  // A tournament from before there were chats.
  await db.doc('tournaments/cup').update({ playerUids: FieldValue.delete() });
  await act('p1', 'openChat');
  assert.deepEqual(await chat(), ['p1', 'p2']);

  await db.doc('tournaments/cup/messages/m1').set({ fromUid: 'p1', text: 'hi' });
  await db.doc('tournaments/cup/messages/m2').set({ fromUid: 'p2', text: 'hi' });
  await deleteAccount(ctx, 'p1');
  assert.deepEqual(await chat(), ['p2']);
  assert.deepEqual((await db.collection('tournaments/cup/messages').get()).docs.map((d) => d.id), ['m2']);
  await deleteAccount(ctx, 'boss');
  assert.equal((await db.collection('tournaments/cup/messages').get()).size, 0);
});

test('unknown actions are refused', async () => {
  for (const action of [undefined, 'toString', '__proto__']) {
    await assert.rejects(act('boss', action), status('invalid-argument'));
  }
});

import { randomInt } from 'node:crypto';
import { FieldValue } from 'firebase-admin/firestore';
import { tell, whenText } from './alerts.js';
import {
  makeDraw as drawFor, minutesOf, PAKISTAN_OFFSET, schedule, standingsOf,
} from './draw.js';
import { resultOfSets, scoreOf } from './scoring.js';
import { fail, isId, planOf, publicSnapshot, rateLimit, text } from './shared.js';

// tournaments/{id}                 details, teams and standings; anyone signed in can open it.
//                                  With `webScores` true, also anyone on the web; see scoreboard.js
// tournaments/{id}/matches/{id}    the schedule and scores. The organiser's app
//                                  writes each point straight to `points`, so
//                                  scoring keeps working on a weak connection;
//                                  firestore.rules allow that and nothing more
// tournaments/{id}/messages/{id}   the chat of the organiser and `playerUids`. Their
//                                  apps write it; see firestore.rules
// tournaments/{id}/private/organiser   { code, removedUids }
// tournamentCodes/{code}           { tournamentId }, server only
// config/app                       { tournamentsNeedPro }, set by hand in the Firebase
//                                  console. Until it is true, anyone can create

const DAY = 86400e3;
const MAX_TEAMS = { knockout: 32, league: 12, groups: 32 };
const MIN_TEAMS = { knockout: 2, league: 2, groups: 6 };
const MAX_FOLLOWERS = 500;
const CODE_LETTERS = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // none that look alike

const refs = (db, id) => {
  if (!isId(id)) fail('invalid-argument', 'Invalid tournament.');
  const doc = db.doc(`tournaments/${id}`);
  return { doc, matches: doc.collection('matches'), secret: doc.collection('private').doc('organiser') };
};

function oneOf(value, options, name) {
  if (!options.includes(value)) fail('invalid-argument', `Invalid ${name}.`);
  return value;
}

function whole(value, min, max, name) {
  if (!Number.isInteger(value) || value < min || value > max) {
    fail('invalid-argument', `The ${name} must be between ${min} and ${max}.`);
  }
  return value;
}

function required(value, max, name) {
  const out = text(value, max, name).trim();
  if (!out) fail('invalid-argument', `Please add the ${name}.`);
  return out;
}

function date(value, name) {
  const ok = typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value)
    && !Number.isNaN(Date.parse(value))
    && new Date(Date.parse(value)).toISOString().slice(0, 10) === value;
  if (!ok) fail('invalid-argument', `Invalid ${name}.`);
  return value;
}

function time(value, name) {
  if (typeof value !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(value)) {
    fail('invalid-argument', `Invalid ${name}.`);
  }
  return value;
}

const today = (now) => new Date(now.getTime() + PAKISTAN_OFFSET).toISOString().slice(0, 10);

/** Keeps only known fields, checked. */
export function cleanDetails(t) {
  if (!t || typeof t !== 'object') fail('invalid-argument', 'Invalid tournament.');
  const format = oneOf(t.format, Object.keys(MAX_TEAMS), 'format');
  const startsOn = date(t.startsOn, 'first day');
  const endsOn = date(t.endsOn, 'last day');
  const registerBy = date(t.registerBy, 'registration deadline');
  if (endsOn < startsOn) fail('invalid-argument', "The last day can't be before the first day.");
  if (Date.parse(endsOn) - Date.parse(startsOn) > 60 * DAY) {
    fail('invalid-argument', 'A tournament can last up to 60 days.');
  }
  if (registerBy > startsOn) {
    fail('invalid-argument', 'Registration has to close by the first day.');
  }
  const s = t.scoring ?? {};
  const bestOf = oneOf(s.bestOf, [1, 3], 'number of sets');
  const dayStart = time(t.dayStart, 'start time');
  const dayEnd = time(t.dayEnd, 'finish time');
  const matchMinutes = whole(t.matchMinutes, 15, 180, 'match length in minutes');
  const length = (minutesOf(dayEnd) - minutesOf(dayStart) + 1440) % 1440 || 1440;
  if (length < matchMinutes) fail('invalid-argument', 'The playing hours are shorter than one match.');
  return {
    name: required(t.name, 80, 'tournament name'),
    club: required(t.club, 200, 'club'),
    area: text(t.area ?? '', 200, 'area').trim(),
    description: text(t.description ?? '', 1000, 'description').trim(),
    format,
    maxTeams: whole(t.maxTeams, MIN_TEAMS[format], MAX_TEAMS[format], 'number of teams'),
    registration: oneOf(t.registration, ['open', 'invite'], 'registration type'),
    startsOn,
    endsOn,
    registerBy,
    // The end of that day in Pakistan.
    registrationEndsAt: new Date(Date.parse(registerBy) + DAY - PAKISTAN_OFFSET),
    dayStart,
    dayEnd,
    matchMinutes,
    courts: whole(t.courts, 1, 12, 'number of courts'),
    scoring: {
      bestOf,
      setTo: oneOf(s.setTo, [4, 6], 'set length'),
      deuce: oneOf(s.deuce, ['advantage', 'golden', 'star'], 'deuce rule'),
      decider: bestOf === 3 ? oneOf(s.decider, ['set', 'super'], 'deciding set') : 'set',
    },
  };
}

const newCode = () =>
  Array.from({ length: 8 }, () => CODE_LETTERS[randomInt(CODE_LETTERS.length)]).join('');

function shuffled(list) {
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** What others see of a player in a tournament. */
function entrant(uid, profile, plan) {
  const p = publicSnapshot(profile, plan);
  return { uid, name: p.name, initials: p.initials ?? '', avatarColor: p.avatarColor ?? null,
    level: p.level ?? null, isPro: p.isPro };
}
const guest = (name) => ({ uid: null, name: required(name, 60, "player's name") });
const uidsOf = (team) => team.players.map((p) => p.uid).filter(Boolean);
const playersOf = (t) => t.teams.flatMap(uidsOf);
/** Rules can't look inside `teams`, so who may chat is kept beside it. */
const withTeams = (teams) => ({ teams, playerUids: playersOf({ teams }) });
const namesOf = (team) => team.players.map((p) => p.name).join(' and ');
const about = (id, t, uid, kind, title, body) =>
  ({ kind, title, body: body ?? t.name, tournamentId: id, fromUid: uid });
const teamId = () => `t${randomInt(2 ** 47).toString(36)}`;

function existing(snapshot) {
  if (!snapshot.exists) fail('not-found', 'This tournament is no longer available.');
  return snapshot.data();
}
function organisedBy(snapshot, uid) {
  const t = existing(snapshot);
  if (t.organiserUid !== uid) fail('permission-denied', 'Only the organiser can do that.');
  return t;
}
function beforeDraw(t) {
  if (t.status !== 'registration') {
    fail('failed-precondition', t.status === 'cancelled'
      ? 'This tournament was cancelled.' : 'The draw has already been made.');
  }
}
function roomFor(t) {
  if (t.teams.length >= t.maxTeams) fail('failed-precondition', 'This tournament is full.');
}

/** Creates a tournament, or changes one before its draw. */
async function save(ctx, uid, { id, details }) {
  const { db, now } = ctx;
  const clean = cleanDetails(details);
  const { doc, secret } = refs(db, id);
  if (!(await doc.get()).exists) await rateLimit(db, `tournament:${uid}`, 20, DAY, now);
  const code = newCode();
  const changed = await db.runTransaction(async (tx) => {
    const [old, profile, entitlement, config] = await tx.getAll(
      doc, db.doc(`users/${uid}`), db.doc(`entitlements/${uid}`), db.doc('config/app'));
    if (old.exists) {
      const t = organisedBy(old, uid);
      beforeDraw(t);
      if (clean.maxTeams < t.teams.length) {
        fail('failed-precondition', `${t.teams.length} teams have already entered.`);
      }
      tx.update(doc, clean);
      const moved = ['startsOn', 'endsOn', 'dayStart', 'dayEnd', 'club'].some((f) => t[f] !== clean[f]);
      return moved ? t : null;
    }
    const plan = planOf(entitlement.data(), now);
    if (config.data()?.tournamentsNeedPro === true && plan !== 'pro') {
      fail('permission-denied', 'Creating tournaments is part of Pro.', { reason: 'needs_pro' });
    }
    if (clean.startsOn < today(now)) {
      fail('invalid-argument', "The first day can't be in the past.");
    }
    if (clean.registerBy < today(now)) {
      fail('invalid-argument', "The registration deadline can't be in the past.");
    }
    tx.create(doc, {
      ...clean,
      status: 'registration',
      organiserUid: uid,
      organiser: entrant(uid, profile.data(), plan),
      memberUids: [uid], // whose "My tournaments" shows it, and who may enter if invite-only
      ...withTeams([]),
      standings: [],
      champion: null,
      createdAt: now,
    });
    tx.create(secret, { code, removedUids: [] });
    tx.create(db.doc(`tournamentCodes/${code}`), { tournamentId: id });
    return null;
  });
  if (changed) {
    await tell(ctx, playersOf(changed), about(id, clean, uid, 'tournamentChanged', 'New date, time or place', clean.name));
  }
}

async function cancel(ctx, uid, { id }) {
  const { db } = ctx;
  const { doc } = refs(db, id);
  const cancelled = await db.runTransaction(async (tx) => {
    const t = organisedBy(await tx.get(doc), uid);
    if (t.status === 'finished') fail('failed-precondition', 'This tournament is already finished.');
    tx.update(doc, { status: 'cancelled' });
    return t.status === 'cancelled' ? null : t;
  });
  if (cancelled) await tell(ctx, playersOf(cancelled), about(id, cancelled, uid, 'tournamentCancelled', 'Tournament cancelled'));
}

/** Enters the caller with a friend, or with a partner given by name. */
async function enter(ctx, uid, { id, partnerUid = null, partnerName = null }) {
  const { db, now } = ctx;
  const { doc, secret } = refs(db, id);
  if (partnerUid !== null && (!isId(partnerUid) || partnerUid === uid)) {
    fail('invalid-argument', 'Invalid partner.');
  }
  const [t, team] = await db.runTransaction(async (tx) => {
    const people = partnerUid ? [uid, partnerUid] : [uid];
    const [snapshot, hidden, friendship, ...docs] = await tx.getAll(
      doc, secret, db.doc(`users/${uid}/friends/${partnerUid ?? 'none'}`),
      ...people.flatMap((p) => [db.doc(`users/${p}`), db.doc(`entitlements/${p}`)]));
    const t = existing(snapshot);
    beforeDraw(t);
    if (now >= t.registrationEndsAt.toDate()) fail('failed-precondition', 'Registration has closed.');
    if (t.registration === 'invite' && !t.memberUids.includes(uid)) {
      fail('permission-denied', 'You need an invite to enter this tournament.', { reason: 'needs_invite' });
    }
    if (people.some((p) => hidden.data().removedUids.includes(p))) {
      fail('permission-denied', 'The organiser has removed this entry. Please contact them.');
    }
    if (partnerUid && friendship.data()?.status !== 'friends') {
      fail('failed-precondition', 'You can only enter with someone on your friends list.');
    }
    const entered = t.teams.flatMap(uidsOf);
    if (entered.includes(uid)) fail('failed-precondition', "You've already entered.");
    if (partnerUid && entered.includes(partnerUid)) {
      fail('failed-precondition', 'Your partner is already in another team.');
    }
    roomFor(t);
    const players = people.map((p, i) =>
      entrant(p, docs[2 * i].data(), planOf(docs[2 * i + 1].data(), now)));
    if (!partnerUid) players.push(guest(partnerName));
    const entry = { id: teamId(), players };
    tx.update(doc, {
      ...withTeams([...t.teams, entry]),
      memberUids: [...new Set([...t.memberUids, ...people])],
    });
    return [t, entry];
  });
  await tell(ctx, [partnerUid], about(id, t, uid, 'tournamentEntered', `${team.players[0].name} entered you both`));
  if (partnerUid !== t.organiserUid) {
    await tell(ctx, [t.organiserUid], about(id, t, uid, 'tournamentNewTeam', 'New team', `${namesOf(team)} entered ${t.name}`));
  }
}

/** For players who aren't in the app. Works after the deadline too. */
async function addTeam({ db }, uid, { id, names }) {
  const { doc } = refs(db, id);
  if (!Array.isArray(names) || names.length !== 2) fail('invalid-argument', 'A team has two players.');
  const players = names.map(guest);
  await db.runTransaction(async (tx) => {
    const t = organisedBy(await tx.get(doc), uid);
    beforeDraw(t);
    roomFor(t);
    tx.update(doc, withTeams([...t.teams, { id: teamId(), players }]));
  });
}

/** The organiser removes a team, or one of its players withdraws it. */
async function removeTeam(ctx, uid, { id, teamId: gone }) {
  const { db } = ctx;
  const { doc, secret } = refs(db, id);
  const removed = await db.runTransaction(async (tx) => {
    const [snapshot, hidden] = await tx.getAll(doc, secret);
    const t = existing(snapshot);
    const team = t.teams.find((x) => x.id === gone);
    if (!team) return null;
    const own = uidsOf(team).includes(uid);
    if (!own && t.organiserUid !== uid) fail('permission-denied', 'Only the organiser can do that.');
    beforeDraw(t);
    const change = withTeams(t.teams.filter((x) => x.id !== gone));
    if (!own) {
      const out = uidsOf(team).filter((x) => x !== t.organiserUid);
      change.memberUids = t.memberUids.filter((x) => !out.includes(x));
      tx.update(secret, { removedUids: [...new Set([...hidden.data().removedUids, ...out])] });
    }
    tx.update(doc, change);
    return { t, team, own };
  });
  if (!removed) return;
  const { t, team, own } = removed;
  const to = own ? [...uidsOf(team), t.organiserUid] : uidsOf(team);
  await tell(ctx, to, about(id, t, uid, 'tournamentTeamOut', own ? 'Team withdrawn' : 'Your team was removed',
    `${namesOf(team)}, ${t.name}`));
}

function withFollowers(t, uids) {
  const memberUids = [...new Set([...t.memberUids, ...uids])];
  if (memberUids.length > MAX_FOLLOWERS) {
    fail('resource-exhausted', 'This tournament has reached its limit of invited players.');
  }
  return memberUids;
}

/** Invites friends of the organiser. It appears in their "My tournaments". */
async function invite(ctx, uid, { id, uids }) {
  const { db } = ctx;
  const { doc, secret } = refs(db, id);
  if (!Array.isArray(uids) || !uids.length || uids.length > 50 || !uids.every(isId)) {
    fail('invalid-argument', 'Choose who to invite.');
  }
  const t = await db.runTransaction(async (tx) => {
    const [snapshot, hidden, ...friends] = await tx.getAll(
      doc, secret, ...uids.map((f) => db.doc(`users/${uid}/friends/${f}`)));
    const t = organisedBy(snapshot, uid);
    beforeDraw(t);
    if (friends.some((f) => f.data()?.status !== 'friends')) {
      fail('failed-precondition', 'You can only invite people on your friends list.');
    }
    tx.update(doc, { memberUids: withFollowers(t, uids) });
    tx.update(secret, { removedUids: hidden.data().removedUids.filter((x) => !uids.includes(x)) });
    return t;
  });
  await tell(ctx, uids.filter((x) => !t.memberUids.includes(x)),
    about(id, t, uid, 'tournamentInvite', `${t.organiser.name} invited you to a tournament`));
}

/** Anyone holding the organiser's code counts as invited. */
async function useCode({ db, now }, uid, { code }) {
  await rateLimit(db, `tournamentCode:${uid}`, 30, 3600e3, now);
  const clean = text(code, 40, 'code').toUpperCase().replace(/[^A-Z0-9]/g, '');
  const wrong = () => fail('not-found', "That code doesn't match a tournament.");
  if (clean.length !== 8) wrong();
  const link = (await db.doc(`tournamentCodes/${clean}`).get()).data();
  if (!link) wrong();
  const { doc, secret } = refs(db, link.tournamentId);
  await db.runTransaction(async (tx) => {
    const [snapshot, hidden] = await tx.getAll(doc, secret);
    const t = existing(snapshot);
    if (hidden.data().removedUids.includes(uid)) {
      fail('permission-denied', 'The organiser has removed this entry. Please contact them.');
    }
    if (!t.memberUids.includes(uid)) tx.update(doc, { memberUids: withFollowers(t, [uid]) });
  });
  return { id: link.tournamentId };
}

/** Lets the players of a tournament from before there were chats into its chat. */
async function openChat({ db }, uid, { id }) {
  const { doc } = refs(db, id);
  await db.runTransaction(async (tx) => {
    const t = existing(await tx.get(doc));
    if (t.organiserUid !== uid && !playersOf(t).includes(uid)) {
      fail('permission-denied', 'The chat is for the organiser and the players.');
    }
    if (!t.playerUids) tx.update(doc, withTeams(t.teams));
  });
}

/** Puts the scores on the website for anyone with the link, or takes them off. */
async function setWebScores({ db }, uid, { id, on }) {
  const { doc } = refs(db, id);
  if (typeof on !== 'boolean') fail('invalid-argument', 'Choose on or off.');
  await db.runTransaction(async (tx) => {
    organisedBy(await tx.get(doc), uid);
    tx.update(doc, { webScores: on });
  });
}

/** Closes registration, makes a random draw and schedules every match. */
async function makeDraw(ctx, uid, { id }) {
  const { db, now } = ctx;
  const { doc, matches: matchesRef } = refs(db, id);
  const t = await db.runTransaction(async (tx) => {
    const t = organisedBy(await tx.get(doc), uid);
    beforeDraw(t);
    if (t.teams.length < MIN_TEAMS[t.format]) {
      fail('failed-precondition', `This format needs at least ${MIN_TEAMS[t.format]} teams.`);
    }
    const { groups, matches } = drawFor(t.format, shuffled(t.teams.map((x) => x.id)));
    const left = schedule(matches, t, now);
    if (left) {
      fail('failed-precondition', `${left} of the ${matches.length} matches don't fit. `
        + 'Add a court or a day, play longer hours, or shorten the matches.', { reason: 'no_time' });
    }
    for (const m of matches) {
      tx.create(matchesRef.doc(m.id), { ...m, points: '', live: false, result: null });
    }
    tx.update(doc, {
      status: 'live',
      standings: groups.map((teams, group) => ({ group, rows: standingsOf(teams, [], t.scoring) })),
    });
    return t;
  });
  await tell(ctx, playersOf(t), about(id, t, uid, 'tournamentDraw', 'The draw is out', `See when you play in ${t.name}`));
}

const untouched = (m) => !m.result && !m.live && m.points === '';

/** Goes back to registration, as long as nothing has been played. */
async function undoDraw({ db }, uid, { id }) {
  const { doc, matches } = refs(db, id);
  await db.runTransaction(async (tx) => {
    const t = organisedBy(await tx.get(doc), uid);
    if (t.status !== 'live') fail('failed-precondition', "There's no draw to undo.");
    const all = await tx.get(matches);
    if (!all.docs.every((d) => untouched(d.data()))) {
      fail('failed-precondition', "Matches have started, so the draw can't be undone.");
    }
    for (const d of all.docs) tx.delete(d.ref);
    tx.update(doc, { status: 'registration', standings: [] });
  });
}

function resultFrom(match, scoring, { points, sets, winner, kind }) {
  if (kind === 'walkover' || kind === 'retired') {
    oneOf(winner, ['a', 'b'], 'winner');
    if (kind === 'walkover') return { result: { kind, winner, sets: [] }, points: '' };
    const s = scoreOf(match.points, scoring);
    const partial = s.games.a + s.games.b > 0 ? [{ ...s.games, unfinished: true }] : [];
    return { result: { kind, winner, sets: [...s.sets, ...partial] }, points: match.points };
  }
  if (sets !== undefined) {
    const r = resultOfSets(sets, scoring);
    if (!r) fail('invalid-argument', "That isn't a finished padel score. Please check it.");
    return { result: { kind: 'played', ...r }, points: '' };
  }
  if (typeof points !== 'string' || !/^[ab]{1,2000}$/.test(points)) {
    fail('invalid-argument', 'Invalid score.');
  }
  const s = scoreOf(points, scoring);
  if (!s.winner) fail('failed-precondition', "This match isn't finished yet.");
  return { result: { kind: 'played', winner: s.winner, sets: s.sets }, points };
}

/**
 * Works out everything that follows from the results: standings, who is in
 * each later match, and the champion. Used both for a new result and for
 * taking one back, so the two can't disagree. Changes `all` and returns the
 * change to the tournament.
 */
export function settle(t, all) {
  const grouped = all.filter((m) => m.stage === 'group');
  const knockouts = all.filter((m) => m.stage === 'knockout').sort((x, y) => x.round - y.round);
  const standings = t.standings.map(({ group, rows }) => ({
    group,
    // Sorted first, so that level teams don't depend on the previous order.
    rows: standingsOf(rows.map((r) => r.team).sort(), grouped.filter((m) => m.group === group), t.scoring),
  }));
  const groupsDone = grouped.every((m) => m.result);
  const winnerOf = (m) => (m.result ? m[m.result.winner] : null);
  const teamFrom = (src) => {
    const [type, first, position] = src.split(':');
    if (type === 'match') return winnerOf(all.find((m) => m.id === first));
    return groupsDone ? standings[Number(first)].rows[Number(position)].team : null;
  };
  for (const m of knockouts) {
    if (m.srcA) m.a = teamFrom(m.srcA);
    if (m.srcB) m.b = teamFrom(m.srcB);
  }
  let champion = null;
  if (knockouts.length) champion = winnerOf(knockouts.at(-1));
  else if (groupsDone) champion = standings[0].rows[0].team;
  return { standings, champion, status: champion ? 'finished' : 'live' };
}

async function tellTeams(ctx, id, t, m, title) {
  const teams = [m.a, m.b].map((x) => t.teams.find((team) => team.id === x));
  await tell(ctx, teams.flatMap(uidsOf), about(id, t, t.organiserUid, 'tournamentMatch', title,
    `${teams.map(namesOf).join(' against ')}. Court ${m.court}, ${whenText(m.startsAt.toMillis())}`));
}

/** The organiser's app moves matches itself, so this follows the database. */
export async function matchChanged(ctx, id, before, after) {
  if (!before || !after?.a || !after.b || after.result) return;
  const at = after.startsAt.toMillis();
  if (before.court === after.court && before.startsAt.toMillis() === at) return;
  if (at <= ctx.now.getTime()) return;
  const t = (await refs(ctx.db, id).doc.get()).data();
  if (t) await tellTeams(ctx, id, t, after, `Your match in ${t.name} has moved`);
}

async function changeMatch(ctx, uid, { id, matchId }, change) {
  const { db } = ctx;
  const { doc, matches } = refs(db, id);
  if (!isId(matchId)) fail('invalid-argument', 'Invalid match.');
  const done = await db.runTransaction(async (tx) => {
    const t = organisedBy(await tx.get(doc), uid);
    if (!['live', 'finished'].includes(t.status)) {
      fail('failed-precondition', "This tournament isn't being played.");
    }
    const docs = (await tx.get(matches)).docs;
    const all = docs.map((d) => d.data());
    const match = all.find((m) => m.id === matchId);
    if (!match) fail('not-found', 'This match is no longer available.');
    const before = new Map(all.map((m) => [m.id, { ...m }]));
    if (change(t, match) === false) return null;
    const update = settle(t, all);
    const next = [];
    for (const m of all) {
      const old = before.get(m.id);
      const moved = m.a !== old.a || m.b !== old.b;
      if (moved && !untouched(old)) {
        fail('failed-precondition', "The next match has already started, so this result can't be changed.");
      }
      if (moved && m.a && m.b) next.push(m);
      if (moved || m === match) {
        tx.update(matches.doc(m.id), { a: m.a, b: m.b, points: m.points, live: m.live, result: m.result });
      }
    }
    tx.update(doc, update);
    return { t, next, champion: t.status === 'finished' ? null : update.champion };
  });
  if (!done) return;
  const { t, next, champion } = done;
  const teamOf = (x) => t.teams.find((team) => team.id === x);
  for (const m of next) {
    await tellTeams(ctx, id, t, m, `Your next match in ${t.name}`);
  }
  if (champion) {
    await tell(ctx, playersOf(t), about(id, t, uid, 'tournamentFinished', `${t.name} is finished`,
      `${namesOf(teamOf(champion))} won`));
  }
}

/** Confirms a result: from the points, a typed-in score, a walkover or a retirement. */
const finishMatch = (ctx, uid, data) => changeMatch(ctx, uid, data, (t, m) => {
  if (m.result) return false; // a retry of the same call
  if (!m.a || !m.b) fail('failed-precondition', "The teams for this match aren't known yet.");
  Object.assign(m, resultFrom(m, t.scoring, data), { live: false });
  return true;
});

/** Takes a result back so that it can be corrected. */
const reopenMatch = (ctx, uid, data) => changeMatch(ctx, uid, data, (t, m) => {
  if (!m.result) return false;
  m.result = null;
  m.live = m.points !== '';
  return true;
});

const ACTIONS = {
  save, cancel, enter, addTeam, removeTeam, invite, useCode, makeDraw, undoDraw, finishMatch, reopenMatch,
  openChat, setWebScores,
};

/** One function for all of them, so that it is usually already running when needed. */
export async function tournament(ctx, uid, data) {
  if (!Object.hasOwn(ACTIONS, data.action)) fail('invalid-argument', 'Unknown action.');
  return (await ACTIONS[data.action](ctx, uid, data)) ?? {};
}

/** For deleting an account. */
export async function forgetPlayer({ db }, uid) {
  const own = await db.collection('tournaments').where('organiserUid', '==', uid).get();
  for (const d of own.docs) {
    const code = (await refs(db, d.id).secret.get()).data()?.code;
    if (code) await db.doc(`tournamentCodes/${code}`).delete();
    await db.recursiveDelete(d.ref);
  }
  const followed = await db.collection('tournaments').where('memberUids', 'array-contains', uid).get();
  await Promise.all(followed.docs.map((d) => db.runTransaction(async (tx) => {
    const { doc } = refs(db, d.id);
    const snapshot = await tx.get(doc);
    if (!snapshot.exists) return;
    const t = snapshot.data();
    tx.update(doc, {
      memberUids: t.memberUids.filter((x) => x !== uid),
      // The team stays, so that the draw and results still make sense.
      ...withTeams(t.teams.map((team) => ({
        ...team,
        players: team.players.map((p) => (p.uid === uid ? { uid: null, name: 'Former player' } : p)),
      }))),
    });
  })));
  // Separate, because a team the organiser removed no longer follows the tournament.
  const removed = await db.collectionGroup('private').where('removedUids', 'array-contains', uid).get();
  await Promise.all(removed.docs.map((d) => d.ref.update({ removedUids: FieldValue.arrayRemove(uid) })));
}

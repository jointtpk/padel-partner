import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { defineSecret } from 'firebase-functions/params';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentCreated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { HttpsError, onCall, onRequest } from 'firebase-functions/v2/https';
import { onMessagePublished } from 'firebase-functions/v2/pubsub';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { deleteAccount as removeAccount } from './account.js';
import * as alerts from './alerts.js';
import { appleVerifier } from './apple.js';
import { requestCode, verifyCode } from './auth.js';
import * as coupons from './coupons.js';
import { sendCodeEmail } from './email.js';
import * as games from './games.js';
import { fetchSubscription } from './google.js';
import { serveInvite } from './invite.js';
import * as places from './places.js';
import { APP_ID, applyPurchase } from './purchases.js';
import * as players from './players.js';
import * as push from './push.js';
import { serveScoreboard } from './scoreboard.js';
import { fail } from './shared.js';
import { matchChanged, tournament as runTournament } from './tournaments.js';

initializeApp();
const db = getFirestore();
const auth = getAuth();
const apple = appleVerifier();
const inEmulator = process.env.FUNCTIONS_EMULATOR === 'true';

// Next to the database, which is in the US: each request makes several trips to
// it but only one to the phone. The app uses the same constant.
setGlobalOptions({ region: 'us-central1', maxInstances: 10 });

const CODE_SECRET = defineSecret('CODE_SECRET');
const CODES_MAIL_PASSWORD = defineSecret('CODES_MAIL_PASSWORD');
// Set either one to "off" to turn the reviewer login off.
const REVIEWER_EMAIL = defineSecret('REVIEWER_EMAIL');
const REVIEWER_CODE = defineSecret('REVIEWER_CODE');

const context = () => ({
  db,
  auth,
  now: new Date(),
  sendEach: async (messages) => {
    if (!inEmulator) return getMessaging().sendEach(messages);
    for (const m of messages) console.log(`Emulator only: push "${m.notification.title}: ${m.notification.body}"`);
    return { responses: messages.map(() => ({ success: true })) };
  },
});

const signInContext = () => ({
  ...context(),
  secret: CODE_SECRET.value(),
  reviewer: { email: REVIEWER_EMAIL.value(), code: REVIEWER_CODE.value() },
  sendEmail: async (to, code) => {
    if (inEmulator) console.log(`Emulator only: code for ${to} is ${code}`);
    else await sendCodeEmail(CODES_MAIL_PASSWORD.value(), to, code);
  },
});

/** Google adds the caller's address last; earlier entries can be made up. */
const ipOf = (request) =>
  String(request.rawRequest.headers['x-forwarded-for'] ?? '').split(',').pop().trim()
  || request.rawRequest.socket?.remoteAddress || 'unknown';

/** Only this server can issue 'custom' sign-ins, and only after a correct code. */
const signedIn = (handler) => onCall(async (request) => {
  if (request.auth?.token?.firebase?.sign_in_provider !== 'custom') {
    fail('unauthenticated', 'Please sign in again.');
  }
  return handler(request.auth.uid, request.data ?? {});
});

export const requestSignInCode = onCall(
  { secrets: [CODE_SECRET, CODES_MAIL_PASSWORD, REVIEWER_EMAIL, REVIEWER_CODE] },
  async (request) => {
    await requestCode(signInContext(), { email: request.data?.email, ip: ipOf(request) });
    return {};
  });

export const verifySignInCode = onCall(
  { secrets: [CODE_SECRET, REVIEWER_EMAIL, REVIEWER_CODE] },
  (request) => verifyCode(signInContext(), {
    email: request.data?.email, code: request.data?.code, ip: ipOf(request),
  }));

export const createGame = signedIn(async (uid, data) => {
  await games.createGame(context(), uid, data.game);
  return {};
});

export const requestToJoin = signedIn(async (uid, data) => {
  return { status: await games.requestToJoin(context(), uid, data) };
});

/** data: { gameId, friendUid, slot: 0 to 3 } */
export const inviteToGame = signedIn(async (uid, data) => {
  await games.inviteToGame(context(), uid, data);
  return {};
});

/** data: { gameId, friendUid? }, with friendUid when the host takes it back */
export const endInvite = signedIn(async (uid, data) => {
  await games.endInvite(context(), uid, data);
  return {};
});

export const startChat = signedIn(async (uid, data) => {
  await games.startChat(context(), uid, data);
  return {};
});

/** data: { action, ... }, see tournaments.js */
export const tournament = signedIn((uid, data) => runTournament(context(), uid, data));

/** data: { query } */
export const searchPlayers = signedIn((uid, data) => players.searchPlayers(context(), uid, data));

/** Keeps what players can be found by up to date with their profiles. */
export const onProfile = onDocumentWritten('users/{uid}', (event) =>
  players.indexPlayer(context(), event.params.uid));

/** data: { input, session, lat?, lng? } */
export const searchPlaces = signedIn((uid, data) => places.searchPlaces(context(), uid, data));

/** data: { id, session } */
export const placeLocation = signedIn((uid, data) => places.placeLocation(context(), uid, data));

export const deleteAccount = signedIn(async (uid) => {
  await removeAccount(context(), uid);
  return {};
});

/** data: { platform: 'ios' | 'android', proof: signed transaction or purchase token } */
export const verifyPurchase = signedIn(async (uid, { platform, proof }) => {
  if (typeof proof !== 'string' || proof.length > 20000) fail('invalid-argument', 'Invalid purchase.');
  let purchase;
  if (platform === 'ios') purchase = await apple.transaction(proof);
  else if (platform === 'android') purchase = await fetchSubscription(proof);
  else fail('invalid-argument', 'Invalid platform.');
  return applyPurchase(context(), purchase, uid);
});

/** data: { code } */
export const claimCoupon = signedIn((uid, data) => coupons.claimCoupon(context(), uid, data));

// For the owner only; coupons.js checks.
/** data: { maxClaims, expiresAt: milliseconds since 1970, note? } */
export const createCoupon = signedIn((uid, data) => coupons.createCoupon(context(), uid, data));
export const listCoupons = signedIn((uid) => coupons.listCoupons(context(), uid));
export const stopCoupon = signedIn((uid, data) => coupons.stopCoupon(context(), uid, data));

/** Public: what a shared game link shows in a browser. */
export const gameInvite = onRequest((req, res) => serveInvite(db, req, res));

/** Public: the scoreboard of a tournament whose organiser turned it on. */
export const tournamentScoreboard = onRequest((req, res) => serveScoreboard(db, req, res));

/** App Store Server Notifications V2: renewals, cancellations and refunds. */
export const appStoreNotifications = onRequest(async (req, res) => {
  try {
    if (req.method !== 'POST' || typeof req.body?.signedPayload !== 'string') {
      res.status(400).end();
      return;
    }
    const purchase = await apple.notification(req.body.signedPayload);
    if (purchase) await applyPurchase(context(), purchase);
    res.status(200).end();
  } catch (e) {
    const rejected = e instanceof HttpsError && e.code === 'invalid-argument';
    if (!rejected) console.error('App Store notification failed:', e.message);
    res.status(rejected ? 400 : 500).end(); // Apple retries after an error
  }
});

/** Google Play real-time developer notifications. The message is only a hint:
 *  the subscription itself is always read from Google Play. */
export const playNotifications = onMessagePublished(
  { topic: 'play-billing', retry: true },
  async (event) => {
    const message = event.data.message.json;
    const token = message?.subscriptionNotification?.purchaseToken;
    if (message?.packageName !== APP_ID || !token) return;
    try {
      await applyPurchase(context(), await fetchSubscription(token));
    } catch (e) {
      if (e instanceof HttpsError && e.code === 'invalid-argument') {
        console.warn('Ignored a Play notification:', e.message);
        return;
      }
      throw e;
    }
  });

/** Every hour: adds finished games to their players' totals. */
export const countGames = onSchedule('every 60 minutes', async () => {
  console.log(`Counted ${await games.countFinishedGames(context())} games`);
});

// ─── Notifications ─────────────────────────────────────────────────────────
// Most of these follow the database, because the app writes messages, friend
// requests and approvals itself. Tournaments add their alerts directly.

/** data: { token, platform: 'ios' | 'android', blocked: uids } */
export const registerDevice = signedIn(async (uid, data) => {
  await push.registerDevice(context(), uid, data);
  return {};
});

/** data: { token } */
export const forgetDevice = signedIn(async (uid, data) => {
  await push.forgetDevice(context(), uid, data);
  return {};
});

const changeOf = (event) => [event.data.before.data(), event.data.after.data()];
/** The same event can arrive twice, so its id names the alert. */
const idOf = (event) => event.id.replaceAll('/', '_');

export const onAlert = onDocumentCreated('users/{uid}/alerts/{id}', (event) =>
  // Without data it was taking away an alert that wasn't there.
  event.data?.data() && alerts.pushAlert(context(), event.params.uid, event.params.id, event.data.data()));

export const onGameMessage = onDocumentCreated('games/{gameId}/messages/{id}', (event) =>
  alerts.gameMessage(context(), event.params.gameId, event.params.id, event.data.data()));

export const onTournamentMessage = onDocumentCreated('tournaments/{tournamentId}/messages/{id}', (event) =>
  alerts.tournamentMessage(context(), event.params.tournamentId, event.params.id, event.data.data()));

export const onDirectMessage = onDocumentCreated('dms/{conversationId}/messages/{id}', (event) =>
  alerts.directMessage(context(), event.params.conversationId, event.params.id, event.data.data()));

export const onJoinRequest = onDocumentWritten('games/{gameId}/requests/{uid}', (event) =>
  alerts.requestChanged(context(), { ...event.params, eventId: idOf(event) }, ...changeOf(event)));

export const onGame = onDocumentWritten('games/{gameId}', (event) =>
  alerts.gameChanged(context(), { ...event.params, eventId: idOf(event) }, ...changeOf(event)));

export const onMatch = onDocumentWritten('tournaments/{tournamentId}/matches/{matchId}', (event) =>
  matchChanged(context(), event.params.tournamentId, ...changeOf(event)));

export const onFriend = onDocumentWritten('users/{uid}/friends/{otherUid}', (event) =>
  alerts.friendChanged(context(), { ...event.params, eventId: idOf(event) }, ...changeOf(event)));

/** Tells players that their game starts within the hour. */
export const remindPlayers = onSchedule('every 10 minutes', () => alerts.remindPlayers(context()));

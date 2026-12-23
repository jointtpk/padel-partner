import { randomInt } from 'node:crypto';
import { describe, withProEnd } from './purchases.js';
import { fail, planOf, rateLimit, text } from './shared.js';

export const COUPON_DAYS = 14;
export const MAX_CLAIMS = 10000;
const DAY = 86400e3;
// No 0/O or 1/I, which are easy to mix up when typing a code.
const ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
const CODE = new RegExp(`^[${ALPHABET}]{8}$`);

const newCode = () => Array.from({ length: 8 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');
const cleanCode = (v) =>
  (typeof v === 'string' && v.length <= 40 ? v.toUpperCase().replace(/[^A-Z0-9]/g, '') : '');

/** `owner: true` on entitlements/{uid} is set by hand in the Firebase console. */
async function requireOwner(db, uid) {
  if ((await db.doc(`entitlements/${uid}`).get()).data()?.owner !== true) {
    fail('permission-denied', 'Only the owner of Padel Partner can manage coupons.');
  }
}

const forOwner = (id, c) => ({
  code: id,
  note: c.note,
  days: c.days,
  claims: c.claims,
  maxClaims: c.maxClaims,
  expiresAt: c.expiresAt.toMillis(),
  stopped: c.stopped,
});

/** Makes one coupon. `expiresAt` is the last moment it can be claimed. */
export async function createCoupon({ db, now }, uid, { maxClaims, expiresAt, note = '' }) {
  await requireOwner(db, uid);
  if (!Number.isInteger(maxClaims) || maxClaims < 1 || maxClaims > MAX_CLAIMS) {
    fail('invalid-argument', `Choose between 1 and ${MAX_CLAIMS} uses.`);
  }
  const left = Number.isInteger(expiresAt) ? expiresAt - now.getTime() : 0;
  if (left <= 0 || left > 366 * DAY) {
    fail('invalid-argument', 'Choose an expiry date within the next year.');
  }
  const ref = db.doc(`coupons/${newCode()}`);
  await ref.create({
    note: text(note, 60, 'note').trim(),
    days: COUPON_DAYS,
    claims: 0,
    maxClaims,
    expiresAt: new Date(expiresAt),
    stopped: false,
    createdBy: uid,
    createdAt: now,
  });
  return forOwner(ref.id, (await ref.get()).data());
}

/** The 200 newest coupons. */
export async function listCoupons({ db }, uid) {
  await requireOwner(db, uid);
  const found = await db.collection('coupons').orderBy('createdAt', 'desc').limit(200).get();
  return { coupons: found.docs.map((d) => forOwner(d.id, d.data())) };
}

/** Ends a coupon early. Players who already claimed it keep their days. */
export async function stopCoupon({ db }, uid, { code }) {
  await requireOwner(db, uid);
  const id = cleanCode(code);
  if (!CODE.test(id)) fail('invalid-argument', 'Invalid code.');
  const ref = db.doc(`coupons/${id}`);
  if (!(await ref.get()).exists) fail('not-found', 'This coupon does not exist.');
  await ref.update({ stopped: true });
  return {};
}

/** Gives the player Pro for the coupon's number of days, starting now. */
export async function claimCoupon({ db, now }, uid, { code }) {
  await rateLimit(db, `coupon:${uid}`, 10, 3600e3, now); // stops guessing
  const id = cleanCode(code);
  const unknown = () => fail('not-found', "That code isn't right. Check it and try again.",
    { reason: 'unknown_coupon' });
  if (!CODE.test(id)) unknown();

  // Claims are kept under the scrambled email, like the trial, so deleting the
  // account and signing up again doesn't allow a second claim.
  const account = (await db.collection('accounts').where('uid', '==', uid).limit(1).get()).docs[0];
  if (!account) fail('failed-precondition', 'Please sign in again.');

  const couponRef = db.doc(`coupons/${id}`);
  const claimRef = couponRef.collection('claims').doc(account.id);
  const entRef = db.doc(`entitlements/${uid}`);
  return db.runTransaction(async (tx) => {
    const [couponDoc, claim, entDoc] = await tx.getAll(couponRef, claimRef, entRef);
    const coupon = couponDoc.data();
    const ent = entDoc.data();
    if (!coupon) unknown();
    if (!ent) fail('failed-precondition', 'Please sign in again.'); // being deleted
    if (claim.exists) {
      fail('already-exists', "You've already used this coupon.", { reason: 'claimed' });
    }
    if (coupon.stopped || coupon.expiresAt.toMillis() <= now.getTime()) {
      fail('failed-precondition', 'This coupon has expired.', { reason: 'expired' });
    }
    if (coupon.claims >= coupon.maxClaims) {
      fail('failed-precondition', 'This coupon has been fully used.', { reason: 'used_up' });
    }
    if (planOf(ent, now) === 'pro') {
      fail('failed-precondition', 'You already have Pro. Claim this coupon when it ends.',
        { reason: 'already_pro' });
    }
    const next = withProEnd({
      ...ent,
      couponEndsAt: new Date(now.getTime() + coupon.days * DAY),
      autoRenews: false,
    });
    tx.update(couponRef, { claims: coupon.claims + 1 });
    tx.create(claimRef, { claimedAt: now });
    tx.set(entRef, next);
    return describe(next, now);
  });
}

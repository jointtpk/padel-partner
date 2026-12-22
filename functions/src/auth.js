import { randomInt, randomUUID } from 'node:crypto';
import { fail, hmac, rateLimit, sameText, sha256, TRIAL_DAYS } from './shared.js';
import { seedReviewer } from './reviewer.js';

export const MAX_ATTEMPTS = 5;
const CODE_LIFETIME = 10 * 60e3;
const HOUR = 3600e3;
const DAY = 24 * HOUR;

export function cleanEmail(value) {
  const email = typeof value === 'string' ? value.trim().toLowerCase() : '';
  if (email.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    fail('invalid-argument', 'Enter a valid email.');
  }
  return email;
}

const isReviewer = (reviewer, email) =>
  !!reviewer && /^\d{6}$/.test(reviewer.code) && reviewer.email.trim().toLowerCase() === email;

/**
 * Emails a six-digit code. The answer never says whether an account exists.
 * The app reviewer's address gets its fixed code and no email.
 */
export async function requestCode({ db, secret, reviewer, sendEmail, now }, { email, ip }) {
  const to = cleanEmail(email);
  await rateLimit(db, `code-ip:${ip}`, 40, HOUR, now);
  await rateLimit(db, `code-email:${to}`, 10, DAY, now);
  // Caps the email bill if someone spreads requests over many addresses.
  await rateLimit(db, 'code-all', 500, HOUR, now);

  const review = isReviewer(reviewer, to);
  const code = review ? reviewer.code : String(randomInt(1e6)).padStart(6, '0');
  const ref = db.doc(`signInCodes/${sha256(to)}`);
  await ref.set({
    codeHash: hmac(secret, `${to}|${code}`),
    attempts: 0,
    expiresAt: new Date(now.getTime() + CODE_LIFETIME),
  });
  if (review) return;
  try {
    await sendEmail(to, code);
  } catch (e) {
    await ref.delete();
    console.error('Sending a sign-in code failed:', e.message);
    fail('unavailable', "Couldn't send the code. Try again.");
  }
}

/**
 * Checks a code and returns a Firebase custom token for the email's account,
 * creating the account on first use. `profile` is null until one is saved.
 */
export async function verifyCode({ db, auth, secret, reviewer, now }, { email, code, ip }) {
  const from = cleanEmail(email);
  if (typeof code !== 'string' || !/^\d{6}$/.test(code)) {
    fail('invalid-argument', 'Enter the 6-digit code.', { reason: 'wrong' });
  }
  await rateLimit(db, `verify-ip:${ip}`, 100, HOUR, now);

  const key = sha256(from);
  const codeRef = db.doc(`signInCodes/${key}`);
  const accountRef = db.doc(`accounts/${key}`);
  const trialRef = db.doc(`trials/${key}`);

  // Failures are returned, not thrown, so that the attempt count is saved.
  const result = await db.runTransaction(async (tx) => {
    const [codeDoc, account, trial] = await tx.getAll(codeRef, accountRef, trialRef);
    const c = codeDoc.data();
    if (!c || c.expiresAt.toMillis() <= now.getTime()) return { error: 'expired' };
    if (c.attempts >= MAX_ATTEMPTS) return { error: 'locked' };
    if (!sameText(c.codeHash, hmac(secret, `${from}|${code}`))) {
      tx.update(codeRef, { attempts: c.attempts + 1 });
      return { error: c.attempts + 1 >= MAX_ATTEMPTS ? 'locked' : 'wrong' };
    }
    tx.delete(codeRef);
    if (account.exists) return { uid: account.data().uid };

    // A UUID, because Apple only accepts UUIDs as a purchase's account token.
    const uid = randomUUID();
    // Deleting an account and signing up again doesn't restart the trial.
    const trialEndsAt = trial.data()?.endsAt
      ?? new Date(now.getTime() + TRIAL_DAYS * DAY);
    tx.create(accountRef, { uid, email: from, createdAt: now });
    tx.set(trialRef, { endsAt: trialEndsAt });
    tx.set(db.doc(`entitlements/${uid}`), { trialEndsAt });
    return { uid, created: true };
  });

  if (result.error) {
    fail('permission-denied', {
      wrong: 'Wrong code. Double-check and try again.',
      expired: 'Code expired. Tap Resend.',
      locked: 'Too many wrong codes. Tap Resend for a new one.',
    }[result.error], { reason: result.error });
  }
  if (result.created && isReviewer(reviewer, from)) await seedReviewer(db, result.uid, now);

  const [token, profile] = await Promise.all([
    auth.createCustomToken(result.uid),
    db.doc(`users/${result.uid}`).get(),
  ]);
  return { token, profile: profile.data() ?? null };
}

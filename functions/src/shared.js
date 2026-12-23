import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import { HttpsError } from 'firebase-functions/v2/https';

export const TRIAL_DAYS = 23;
/** What a free account may do per calendar month, Pakistan time. */
export const FREE_LIMITS = { host: 2, join: 4, chat: 5 };

export const fail = (code, message, details) => {
  throw new HttpsError(code, message, details);
};

export const sha256 = (value) => createHash('sha256').update(value).digest('hex');
export const hmac = (secret, value) =>
  createHmac('sha256', secret).update(value).digest('hex');
export const sameText = (a, b) =>
  timingSafeEqual(Buffer.from(sha256(a)), Buffer.from(sha256(b)));

export const isId = (v) => typeof v === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(v);

export function text(value, max, name) {
  if (typeof value !== 'string' || value.length > max) {
    fail('invalid-argument', `Invalid ${name}.`);
  }
  return value;
}

/** Fixed-window counter. Throws once `key` has been used `max` times. */
export async function rateLimit(db, key, max, windowMs, now) {
  const ref = db.doc(`rateLimits/${sha256(key)}`);
  const allowed = await db.runTransaction(async (tx) => {
    const data = (await tx.get(ref)).data();
    const fresh = !data || data.expiresAt.toMillis() <= now.getTime();
    const count = fresh ? 0 : data.count;
    if (count >= max) return false;
    tx.set(ref, {
      count: count + 1,
      expiresAt: fresh ? new Date(now.getTime() + windowMs) : data.expiresAt,
    });
    return true;
  });
  if (!allowed) {
    fail('resource-exhausted', 'Too many tries. Please wait and try again.',
      { reason: 'rate_limit' });
  }
}

/** '2026-12' in Pakistan (UTC+5, no daylight saving). */
export const monthKey = (now) =>
  new Date(now.getTime() + 5 * 3600e3).toISOString().slice(0, 7);

/** 'pro' | 'trial' | 'free' for an entitlements/{uid} document. */
export function planOf(entitlement, now) {
  if (entitlement?.proExpiresAt?.toMillis() > now.getTime()) return 'pro';
  if (entitlement?.trialEndsAt?.toMillis() > now.getTime()) return 'trial';
  return 'free';
}

const PUBLIC_FIELDS = ['name', 'handle', 'level', 'tier', 'badge', 'avatarColor',
  'initials', 'city', 'age', 'gender', 'bio', 'tags'];

/** The part of a stored profile other players may see. */
export function publicSnapshot(profile, plan, stats) {
  if (!profile) fail('failed-precondition', 'Finish your profile first.');
  const out = { id: 'me', isPro: plan === 'pro' };
  for (const f of PUBLIC_FIELDS) if (profile[f] !== undefined) out[f] = profile[f];
  out.wins = 0; // nobody records results
  out.games = stats?.games ?? 0; // counted by the server, never taken from the app
  return out;
}

import { fail, isId, sha256, text } from './shared.js';

// devices/{hash of the push token}   { uid, token, platform, tone, blocked, updatedAt }, server only.
// Keyed by the token, so a phone only ever belongs to who signed in on it last.

const MAX_DEVICES = 10;
const MAX_BLOCKED = 500;
const HOUR = 3600e3;

const deviceRef = (db, token) => {
  if (!text(token, 4096, 'device')) fail('invalid-argument', 'Invalid device.');
  return db.doc(`devices/${sha256(token)}`);
};

/** `tone` says that the app on it has our own sound (tool/make_tone.py);
 *  older versions don't.
 *  `blocked` are the players blocked on that phone. They never cause a push there. */
export async function registerDevice({ db, now }, uid, { token, platform, tone, blocked = [] }) {
  const ref = deviceRef(db, token);
  if (!['ios', 'android'].includes(platform)) fail('invalid-argument', 'Invalid platform.');
  if (!Array.isArray(blocked) || !blocked.every(isId)) fail('invalid-argument', 'Invalid block list.');
  await ref.set({ uid, token, platform, tone: tone === true, blocked: blocked.slice(-MAX_BLOCKED), updatedAt: now });
  const mine = (await db.collection('devices').where('uid', '==', uid).get()).docs;
  const oldest = mine.sort((a, b) => b.data().updatedAt.toMillis() - a.data().updatedAt.toMillis());
  await Promise.all(oldest.slice(MAX_DEVICES).map((d) => d.ref.delete()));
}

/** On signing out. Does nothing if someone else has signed in on that phone since. */
export async function forgetDevice({ db }, uid, { token }) {
  const ref = deviceRef(db, token);
  await db.runTransaction(async (tx) => {
    if ((await tx.get(ref)).data()?.uid === uid) tx.delete(ref);
  });
}

const GONE = ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'];

/**
 * Shows a notification on every phone of `uids`. `data` tells the app what to
 * open. `tag` is unique to the event, so if it is sent twice it shows once.
 * `sendEach` is Firebase Messaging's.
 */
export async function push({ db, now, sendEach }, uids, n) {
  const found = await Promise.all([...new Set(uids)].map((uid) =>
    db.collection('devices').where('uid', '==', uid).get()));
  const devices = found.flatMap((q) => q.docs).filter((d) => !d.data().blocked.includes(n.fromUid));
  const ttl = n.ttlMs ?? 48 * HOUR;
  const data = Object.fromEntries(Object.entries({ ...n.data, title: n.title })
    .filter(([, v]) => v != null).map(([k, v]) => [k, String(v)]));
  for (let i = 0; i < devices.length; i += 500) {
    const batch = devices.slice(i, i + 500);
    const { responses } = await sendEach(batch.map((d) => d.data()).map(({ token, tone }) => ({
      token,
      notification: { title: n.title, body: n.body },
      data,
      android: {
        priority: 'high',
        ttl,
        // The sound here is for Android 7 and older. Later it belongs to the
        // channel, and MainActivity.kt creates these.
        notification: { tag: n.tag, channelId: tone ? `${n.channel}_tone` : n.channel, ...(tone && { sound: 'padel_tone' }) },
      },
      apns: {
        headers: {
          'apns-collapse-id': n.tag.slice(0, 64),
          'apns-expiration': String(Math.floor((now.getTime() + ttl) / 1000)),
        },
        payload: { aps: { sound: tone ? 'padel_tone.wav' : 'default', ...(n.thread && { threadId: n.thread }) } },
      },
    })));
    await Promise.all(responses.map((r, j) => {
      if (r.success) return null;
      if (GONE.includes(r.error?.code)) return batch[j].ref.delete();
      console.error('Push failed:', r.error?.code, r.error?.message);
      return null;
    }));
  }
}

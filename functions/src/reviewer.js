// Sample content for the login given to Apple's and Google's app reviewers.
// It is an ordinary account: nothing else in the server treats it specially.

const TEAM = 'padel-partner-team';
const person = (name, handle, initials) => ({
  id: 'me', name, handle, initials, level: 2.5, tier: 'regular', badge: 'Regular',
  avatarColor: 0xffb7f4a1, city: 'Karachi', wins: 0, games: 0, age: 30,
  gender: 'M', tags: {}, isPro: false,
});

export async function seedReviewer(db, uid, now) {
  const batch = db.batch();
  const thread = db.doc(`dms/${[TEAM, uid].sort().join('__')}`);
  batch.set(db.doc(`users/${uid}`), person('App Reviewer', '@appreviewer', 'AR'));
  batch.set(db.doc(`users/${uid}/friends/${TEAM}`), {
    status: 'friends', otherUid: TEAM, updatedAt: now,
    otherSnapshot: person('Padel Partner Team', '@padelpartner', 'PP'),
  });
  batch.set(thread, { members: [TEAM, uid].sort(), startedBy: TEAM, createdAt: now });
  batch.set(thread.collection('messages').doc(), {
    fromUid: TEAM, text: 'Welcome! This is a sample chat.', t: '9:00 AM', createdAt: now,
  });
  await batch.commit();
}

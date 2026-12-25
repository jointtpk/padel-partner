import { forgetPlayer } from './tournaments.js';

/**
 * Deletes everything stored about `uid`. Kept on purpose: abuse reports, a
 * hash of the email with its trial end date and the coupons it claimed, so
 * neither can be repeated, and the dates of purchases under a hash of the store's purchase id.
 */
export async function deleteAccount({ db, auth }, uid) {
  const removeAll = async (query) => {
    const docs = (await query.get()).docs;
    await Promise.all(docs.map((d) => db.recursiveDelete(d.ref)));
  };

  await removeAll(db.collection('games').where('hostUid', '==', uid));

  const joined = await db.collection('games').where('playerIds', 'array-contains', uid).get();
  await Promise.all(joined.docs.map((d) => db.runTransaction(async (tx) => {
    const game = (await tx.get(d.ref)).data();
    if (!game?.playerIds.includes(uid)) return;
    const { [uid]: _, ...playerSnapshots } = game.playerSnapshots ?? {};
    const { [uid]: __, ...positions } = game.positions ?? {};
    tx.update(d.ref, {
      playerIds: game.playerIds.filter((id) => id !== uid),
      spots: Math.min(game.spots + 1, game.total - 1),
      playerSnapshots,
      positions,
    });
  })));

  await forgetPlayer({ db }, uid);
  await removeAll(db.collectionGroup('messages').where('fromUid', '==', uid));
  await removeAll(db.collectionGroup('friends').where('otherUid', '==', uid));
  await removeAll(db.collection('devices').where('uid', '==', uid));
  // Unlinked, not deleted, so that a running subscription can move to a new
  // account but a refunded one can't be used again.
  const purchases = await db.collection('purchases').where('uid', '==', uid).get();
  await Promise.all(purchases.docs.map((d) => d.ref.update({ uid: null })));
  // The profile goes first: from then on no alert is added for or about this
  // player (see alert in alerts.js), so the clean-up after it misses none.
  await db.doc(`users/${uid}`).delete();
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(`directory/${uid}`).delete();
  await db.doc(`photos/${uid}`).delete();
  await removeAll(db.collectionGroup('alerts').where('fromUid', '==', uid));
  // After the profile, because removing a waiting request reads as a cancelled
  // game, which this player would be told about.
  await removeAll(db.collectionGroup('requests').where('userId', '==', uid));
  await db.doc(`entitlements/${uid}`).delete();
  await db.doc(`stats/${uid}`).delete();

  // Last, so that a failure above can be retried from the same account.
  const accounts = await db.collection('accounts').where('uid', '==', uid).get();
  await Promise.all(accounts.docs.map((d) => d.ref.delete()));
  await auth.deleteUser(uid).catch((e) => {
    if (e.code !== 'auth/user-not-found') throw e;
  });
}

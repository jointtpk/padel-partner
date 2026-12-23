import { fail, planOf, sha256 } from './shared.js';

export const PRODUCTS = ['padel_pro_monthly', 'padel_pro_annual'];
export const APP_ID = 'pk.jointt.padelpartner';

/**
 * A store-verified subscription:
 *   id          stable across renewals
 *   productId, platform ('ios' | 'android')
 *   expiresAt   Date, or null if it isn't giving access
 *   revoked     refunded or taken back by the store
 *   autoRenews  undefined when this proof doesn't say
 *   offerCode   true for the period given by an App Store offer code
 *   accountUid  the account the app attached when buying, if any
 *   current     true when just fetched from the store, false for a signed
 *               proof that may be old
 */

/**
 * Records a verified purchase and updates Pro. With `uid`, links the purchase
 * to that account; without it (store notifications), updates whichever
 * account it is already linked to.
 */
export async function applyPurchase({ db, now }, purchase, uid = null) {
  if (!PRODUCTS.includes(purchase.productId)) {
    fail('invalid-argument', 'Unknown product.');
  }
  const key = sha256(`${purchase.platform}:${purchase.id}`);
  const ref = db.doc(`purchases/${key}`);

  return db.runTransaction(async (tx) => {
    const link = (await tx.get(ref)).data();
    // The account that bought it, unless that account has been deleted: then
    // whoever restores the purchase next may use what was paid for.
    let buyer = link?.uid;
    const boughtBy = purchase.accountUid?.toLowerCase();
    if (!buyer && boughtBy && boughtBy !== uid
      && (await tx.get(db.doc(`entitlements/${boughtBy}`))).exists) buyer = boughtBy;
    if (uid && buyer && buyer !== uid) {
      fail('permission-denied', 'This purchase belongs to another Padel Partner account.',
        { reason: 'other_account' });
    }
    const owner = uid ?? link?.uid ?? null;
    if (!owner && !link) return null;
    const entRef = owner && db.doc(`entitlements/${owner}`);
    const ent = (owner && (await tx.get(entRef)).data()) || {};

    let expires = purchase.expiresAt?.getTime() ?? 0;
    const known = link?.expiresAt?.toMillis() ?? 0;
    let revokedUpTo = link?.revokedUpTo?.toMillis() ?? 0;
    if (purchase.revoked) {
      revokedUpTo = Math.max(revokedUpTo, expires, known);
      expires = 0;
    } else if (!purchase.current) {
      // An old signed proof can neither undo a refund nor shorten a renewal.
      if (expires <= revokedUpTo) expires = 0;
      else expires = Math.max(expires, known);
    }

    const autoRenews = purchase.revoked ? false
      // Our App Store codes are set up not to renew, see pro-subscription.md.
      : purchase.autoRenews ?? link?.autoRenews ?? !purchase.offerCode;
    tx.set(ref, {
      uid: owner,
      platform: purchase.platform,
      productId: purchase.productId,
      expiresAt: new Date(expires),
      revokedUpTo: new Date(revokedUpTo),
      autoRenews,
      updatedAt: now,
    });

    if (!owner) return null; // its account was deleted; dates kept up to date

    // Another, longer-running subscription on the same account wins.
    const currentPro = ent.storeExpiresAt?.toMillis() ?? 0;
    if (ent.purchaseKey === key || expires > currentPro) {
      const next = withProEnd({
        ...ent,
        storeExpiresAt: new Date(expires),
        productId: purchase.productId,
        platform: purchase.platform,
        autoRenews,
        purchaseKey: key,
      });
      tx.set(entRef, next);
      return describe(next, now);
    }
    return describe(ent, now);
  });
}

const millis = (v) => (v instanceof Date ? v.getTime() : v?.toMillis() ?? null);

/**
 * Pro can come from a subscription and from a coupon. `proExpiresAt` is always
 * the later of the two, and is the only date that plan checks read.
 */
export const withProEnd = (ent) => ({
  ...ent,
  proExpiresAt: new Date(Math.max(millis(ent.storeExpiresAt) ?? 0, millis(ent.couponEndsAt) ?? 0)),
});

/** The answer sent to the app. Times are milliseconds since 1970. */
export function describe(ent, now) {
  const at = (v) => (v == null ? undefined : { toMillis: () => millis(v) });
  return {
    plan: planOf({ proExpiresAt: at(ent.proExpiresAt), trialEndsAt: at(ent.trialEndsAt) }, now),
    expiresAt: millis(ent.proExpiresAt),
    trialEndsAt: millis(ent.trialEndsAt),
    couponEndsAt: millis(ent.couponEndsAt),
    productId: ent.productId ?? null,
    autoRenews: ent.autoRenews ?? false,
  };
}

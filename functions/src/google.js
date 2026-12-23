import { GoogleAuth } from 'google-auth-library';
import { APP_ID, PRODUCTS } from './purchases.js';
import { fail } from './shared.js';

const auth = new GoogleAuth({ scopes: 'https://www.googleapis.com/auth/androidpublisher' });
const ENTITLED = ['SUBSCRIPTION_STATE_ACTIVE', 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
  'SUBSCRIPTION_STATE_CANCELED']; // cancelled: paid until expiry

export function parseSubscription(token, sub) {
  const line = (sub.lineItems ?? [])
    .filter((l) => PRODUCTS.includes(l.productId))
    .sort((a, b) => new Date(b.expiryTime) - new Date(a.expiryTime))[0];
  if (!line) fail('invalid-argument', 'Unknown product.');
  return {
    platform: 'android',
    id: token,
    productId: line.productId,
    expiresAt: ENTITLED.includes(sub.subscriptionState) ? new Date(line.expiryTime) : null,
    revoked: false,
    autoRenews: line.autoRenewingPlan?.autoRenewEnabled === true,
    accountUid: sub.externalAccountIdentifiers?.obfuscatedExternalAccountId,
    current: true,
  };
}

/** Asks Google Play about a purchase token. */
export async function fetchSubscription(token) {
  if (typeof token !== 'string' || !/^[\w.-]{10,2000}$/.test(token)) {
    fail('invalid-argument', 'Invalid purchase.');
  }
  const url = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'
    + `${APP_ID}/purchases/subscriptionsv2/tokens/${encodeURIComponent(token)}`;
  try {
    const client = await auth.getClient();
    return parseSubscription(token, (await client.request({ url })).data);
  } catch (e) {
    if (e.httpErrorCode) throw e;
    const status = e.response?.status ?? e.status;
    if ([400, 404, 410].includes(status)) {
      fail('invalid-argument', "Google Play doesn't recognise this purchase.");
    }
    console.error('Google Play check failed:', status, e.message);
    fail('unavailable', "Couldn't check the purchase. Try again.");
  }
}

import { readFileSync } from 'node:fs';
import {
  Environment, OfferType, SignedDataVerifier, VerificationException, VerificationStatus,
} from '@apple/app-store-server-library';
import { APP_ID } from './purchases.js';
import { fail } from './shared.js';

const APPLE_APP_ID = 6850622308;
const appleRoots = [readFileSync(new URL('../certs/AppleRootCA-G3.cer', import.meta.url))];

/** `roots` and `online` are only changed by tests. */
export function appleVerifier({ roots = appleRoots, online = true } = {}) {
  // TestFlight and App Review purchases are signed for Sandbox.
  const verifiers = Object.fromEntries([Environment.PRODUCTION, Environment.SANDBOX].map(
    (env) => [env, new SignedDataVerifier(roots, online, env, APP_ID, APPLE_APP_ID)]));

  /** Only picks a verifier. Nothing here is trusted until that verifier agrees. */
  const pick = (jws, read) => {
    try {
      const payload = JSON.parse(Buffer.from(jws.split('.')[1], 'base64url').toString());
      const v = verifiers[read(payload)];
      if (v) return v;
    } catch { /* fall through */ }
    return fail('invalid-argument', 'Invalid purchase.');
  };

  const checked = async (work) => {
    try {
      return await work();
    } catch (e) {
      if (!(e instanceof VerificationException)) throw e;
      if (e.status === VerificationStatus.RETRYABLE_VERIFICATION_FAILURE) {
        fail('unavailable', "Couldn't check the purchase. Try again.");
      }
      return fail('invalid-argument', "Apple's signature on this purchase isn't valid.");
    }
  };

  const toPurchase = (t, renewal) => ({
    platform: 'ios',
    id: t.originalTransactionId,
    productId: t.productId,
    expiresAt: t.expiresDate ? new Date(t.expiresDate) : null,
    revoked: t.revocationDate != null,
    autoRenews: renewal ? renewal.autoRenewStatus === 1 : undefined,
    accountUid: t.appAccountToken,
    offerCode: t.offerType === OfferType.OFFER_CODE,
    current: false,
  });

  return {
    async transaction(jws) {
      const v = pick(jws, (p) => p.environment);
      return toPurchase(await checked(() => v.verifyAndDecodeTransaction(jws)));
    },
    /** Returns null for notifications that aren't about a subscription. */
    async notification(jws) {
      const v = pick(jws, (p) => p.data?.environment ?? p.summary?.environment);
      return checked(async () => {
        const { data } = await v.verifyAndDecodeNotification(jws);
        if (!data?.signedTransactionInfo) return null;
        const t = await v.verifyAndDecodeTransaction(data.signedTransactionInfo);
        const renewal = data.signedRenewalInfo
          ? await v.verifyAndDecodeRenewalInfo(data.signedRenewalInfo) : null;
        return toPurchase(t, renewal);
      });
    },
  };
}

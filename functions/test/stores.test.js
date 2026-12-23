// Purchase proofs, checked against a made-up "Apple" certificate chain.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createSign } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, test } from 'node:test';
import { appleVerifier } from '../src/apple.js';
import { parseSubscription } from '../src/google.js';

/** Root, intermediate and leaf with the marker extensions Apple uses. */
function makeChain(dir, name) {
  const at = (f) => join(dir, `${name}-${f}`);
  const run = (...args) => execFileSync('openssl', args, { stdio: 'pipe' });
  const key = (f) => run('ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', at(`${f}.key`));
  const issue = (f, issuer, ext) => {
    key(f);
    writeFileSync(at(`${f}.ext`), ext);
    run('req', '-new', '-key', at(`${f}.key`), '-subj', `/CN=${name}-${f}`, '-out', at(`${f}.csr`));
    run('x509', '-req', '-in', at(`${f}.csr`), '-CA', at(`${issuer}.pem`), '-CAkey', at(`${issuer}.key`),
      '-set_serial', '2', '-days', '30', '-extfile', at(`${f}.ext`), '-out', at(`${f}.pem`));
  };
  key('root');
  run('req', '-x509', '-new', '-key', at('root.key'), '-subj', `/CN=${name}-root`, '-days', '30', '-out', at('root.pem'));
  issue('mid', 'root', 'basicConstraints=critical,CA:TRUE\n1.2.840.113635.100.6.2.1=ASN1:NULL\n');
  issue('leaf', 'mid', 'basicConstraints=CA:FALSE\n1.2.840.113635.100.6.11.1=ASN1:NULL\n');
  const der = (f) => Buffer.from(
    readFileSync(at(`${f}.pem`), 'utf8').replace(/-----[^-]+-----|\s/g, ''), 'base64');
  const leafKey = readFileSync(at('leaf.key'));
  return {
    root: der('root'),
    sign(payload) {
      const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
      const x5c = ['leaf', 'mid', 'root'].map((f) => der(f).toString('base64'));
      const body = `${b64({ alg: 'ES256', x5c })}.${b64(payload)}`;
      const sig = createSign('SHA256').update(body).sign({ key: leafKey, dsaEncoding: 'ieee-p1363' });
      return `${body}.${sig.toString('base64url')}`;
    },
  };
}

const UID = '7f3c1f6e-0d0b-4c56-9a64-2f3f0a7f5f11';
const NOW = Date.now();
const transaction = (over = {}) => ({
  transactionId: '2', originalTransactionId: '1', bundleId: 'pk.jointt.padelpartner',
  productId: 'padel_pro_monthly', purchaseDate: NOW - 1000, originalPurchaseDate: NOW - 1000,
  expiresDate: NOW + 1e9, quantity: 1, type: 'Auto-Renewable Subscription',
  appAccountToken: UID, inAppOwnershipType: 'PURCHASED', signedDate: NOW,
  environment: 'Sandbox', ...over,
});
const rejected = (p) => assert.rejects(p, (e) => e.code === 'invalid-argument');

let dir; let real; let fake; let apple;
before(() => {
  dir = mkdtempSync(join(tmpdir(), 'chain-'));
  real = makeChain(dir, 'real');
  fake = makeChain(dir, 'fake');
  apple = appleVerifier({ roots: [real.root], online: false });
});
after(() => rmSync(dir, { recursive: true }));

describe('Apple', () => {
  test('accepts a properly signed transaction', async () => {
    const p = await apple.transaction(real.sign(transaction()));
    assert.equal(p.id, '1');
    assert.equal(p.accountUid, UID);
    assert.equal(p.expiresAt.getTime(), NOW + 1e9);
    assert.equal(p.revoked, false);
  });
  test('refuses forged, altered and unsigned transactions', async () => {
    await rejected(apple.transaction(fake.sign(transaction())));
    const [h, , s] = real.sign(transaction()).split('.');
    const altered = Buffer.from(JSON.stringify(transaction({ expiresDate: NOW + 1e12 }))).toString('base64url');
    await rejected(apple.transaction(`${h}.${altered}.${s}`));
    const none = Buffer.from('{"alg":"none"}').toString('base64url');
    await rejected(apple.transaction(`${none}.${altered}.`));
    await rejected(apple.transaction('rubbish'));
    await rejected(apple.transaction(''));
  });
  test('the real Apple root refuses our made-up chain', () =>
    rejected(appleVerifier({ online: false }).transaction(real.sign(transaction()))));
  test('refuses another app and unsigned Xcode test purchases', async () => {
    await rejected(apple.transaction(real.sign(transaction({ bundleId: 'com.other' }))));
    await rejected(apple.transaction(real.sign(transaction({ environment: 'Xcode' }))));
    await rejected(apple.transaction(real.sign(transaction({ environment: 'LocalTesting' }))));
  });
  test('reads refunds and cancelled renewals from notifications', async () => {
    const notification = (t, renew) => real.sign({
      notificationType: 'REFUND', notificationUUID: 'x', version: '2.0', signedDate: NOW,
      data: {
        environment: 'Sandbox', bundleId: 'pk.jointt.padelpartner',
        signedTransactionInfo: real.sign(t),
        signedRenewalInfo: real.sign({
          originalTransactionId: '1', autoRenewProductId: t.productId, productId: t.productId,
          autoRenewStatus: renew, environment: 'Sandbox', signedDate: NOW,
        }),
      },
    });
    const refund = await apple.notification(notification(transaction({ revocationDate: NOW }), 0));
    assert.equal(refund.revoked, true);
    assert.equal(refund.autoRenews, false);
    assert.equal((await apple.notification(notification(transaction(), 1))).autoRenews, true);
    await rejected(apple.notification(fake.sign({
      notificationType: 'TEST', data: { environment: 'Sandbox', bundleId: 'pk.jointt.padelpartner' },
    })));
  });
});

describe('Google Play', () => {
  const sub = (state, over = {}) => ({
    subscriptionState: `SUBSCRIPTION_STATE_${state}`,
    externalAccountIdentifiers: { obfuscatedExternalAccountId: UID },
    lineItems: [{ productId: 'padel_pro_annual', expiryTime: '2027-01-01T00:00:00Z', autoRenewingPlan: { autoRenewEnabled: true } }],
    ...over,
  });
  test('paid states give access, including cancelled but not yet expired', () => {
    for (const s of ['ACTIVE', 'IN_GRACE_PERIOD', 'CANCELED']) {
      assert.equal(parseSubscription('t', sub(s)).expiresAt.getUTCFullYear(), 2027, s);
    }
  });
  test('pending, paused, held and expired give none', () => {
    for (const s of ['PENDING', 'PAUSED', 'ON_HOLD', 'EXPIRED', 'UNSPECIFIED']) {
      assert.equal(parseSubscription('t', sub(s)).expiresAt, null, s);
    }
  });
  test('refuses products that are not Pro', () => {
    assert.throws(() => parseSubscription('t', sub('ACTIVE', {
      lineItems: [{ productId: 'something_else', expiryTime: '2027-01-01T00:00:00Z' }],
    })));
  });
});

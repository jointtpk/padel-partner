import assert from 'node:assert/strict';
import { test } from 'node:test';
import { SMTPServer } from 'smtp-server';
import { codeEmail, sendCodeEmail } from '../src/email.js';

/** A mail server on this machine that accepts one password. */
async function withServer(run) {
  const received = [];
  const server = new SMTPServer({
    disabledCommands: ['STARTTLS'],
    allowInsecureAuth: true,
    onAuth: ({ username, password }, _, done) =>
      password === 'right' ? done(null, { user: username }) : done(new Error('Wrong password')),
    onData(stream, { user, envelope }, done) {
      let raw = '';
      stream.on('data', (d) => { raw += d; }).on('end', () => {
        received.push({ user, from: envelope.mailFrom.address, to: envelope.rcptTo.map((r) => r.address), raw });
        done();
      });
    },
  });
  server.on('error', () => {});
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
  try {
    await run({ host: '127.0.0.1', port: server.server.address().port, secure: false, ignoreTLS: true });
  } finally {
    await new Promise((ok) => server.close(ok));
  }
  return received;
}

test('sends the code from our own mailbox to one address', async () => {
  const [mail, ...others] = await withServer((server) => sendCodeEmail('right', 'player@example.com', '012345', server));
  assert.equal(others.length, 0);
  assert.equal(mail.user, 'codes@jointt.pk');
  assert.equal(mail.from, 'codes@jointt.pk');
  assert.deepEqual(mail.to, ['player@example.com']);
  assert.match(mail.raw, /^From: Padel Partner <codes@jointt\.pk>\r$/m);
  assert.match(mail.raw, /^Reply-To: padel@jointt\.pk\r$/m);
  assert.match(mail.raw, /^Content-Type: multipart\/alternative;/m);
  assert.deepEqual(mail.raw.match(/^Content-Type: text\/.*$/gm).map((l) => l.trim()),
    ['Content-Type: text/plain; charset=utf-8', 'Content-Type: text/html; charset=utf-8']);
});

test('the plain text is the agreed wording', () => {
  assert.equal(codeEmail('player@example.com', '012345').text, `Your Padel Partner verification code is: 012345

This code is valid for 10 minutes and can only be used once.

Don't share this code with anyone. We'll never ask for it by phone or email.

If you didn't request this code, you can ignore this email.

Padel Partner
Need help? padel@jointt.pk
`);
});

test('is laid out so that mail apps recognise the code', () => {
  const { subject, html, text } = codeEmail('player@example.com', '012345');
  assert.equal(subject, 'Your Padel Partner verification code');
  assert.match(html, /is:<\/p>\s*<p [^>]*>012345<\/p>\s*<\/td>/, 'the code follows its label in one cell, in one piece');

  const [, preheader, body] = html.match(/<div style="display:none[^>]*>([^<]*)<\/div>([^]*)<\/body>/);
  assert.equal(preheader, 'Enter it in the app within 10 minutes.');
  const words = (s) => s.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim().toLowerCase();
  assert.equal(words(body).replace('see you on court! ', ''), words(text), 'both parts say the same');
  assert.deepEqual(words(body).match(/\d+/g), ['012345', '10']);
  assert.doesNotMatch(html, /http|<a |<img|<button|<script/);
});

test('an address with a comma stays one address', async () => {
  const mails = await withServer((server) =>
    sendCodeEmail('right', 'a,b@example.com', '012345', server).catch(() => {}));
  for (const { to } of mails) assert.equal(to.length, 1);
});

test('a refused password is an error', async () => {
  const mails = await withServer((server) =>
    assert.rejects(sendCodeEmail('wrong', 'player@example.com', '012345', server), { code: 'EAUTH' }));
  assert.equal(mails.length, 0);
});

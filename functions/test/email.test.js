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
  assert.match(mail.raw, /Content-Type: text\/plain/);
  assert.match(mail.raw, /Content-Type: text\/html/);
});

test('says the code and how long it works, with one link that fills it in', () => {
  const { html, text } = codeEmail('player@example.com', '012345');
  for (const body of [html, text]) {
    assert.match(body, /Type 012345 in the app within 10 minutes/);
    assert.doesNotMatch(body, /<img/);
  }
  const link = 'https://padelpartner-74b7d.web.app/code.html#012345';
  assert.ok(text.includes(`tap ${link} to`));
  assert.ok(html.includes(`<a href="${link}">${link}</a>`));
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

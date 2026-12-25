import { readFileSync } from 'node:fs';
import nodemailer from 'nodemailer';

// The mailbox at Hostinger (Titan) that codes come from. Its domain's SPF, DKIM
// and DMARC records cover mail sent this way, which keeps it out of spam.
const SENDER = 'codes@jointt.pk';
const SUPPORT = 'padel@jointt.pk';

const html = readFileSync(new URL('./verification-code.html', import.meta.url), 'utf8');

/** The email for a code, for nodemailer. */
export const codeEmail = (to, code) => ({
  from: { name: 'Padel Partner', address: SENDER },
  // As an object, so that no address can be read as a list of several.
  to: { name: '', address: to },
  replyTo: SUPPORT,
  subject: 'Your Padel Partner verification code',
  text: `Your Padel Partner verification code is ${code}

Enter it in the app to continue. It expires in 10 minutes.

Never share this code with anyone. If you didn't request it, you can ignore this email.

Need help? ${SUPPORT}
Padel Partner is run by JOINTT (PRIVATE) LIMITED, Pakistan
`,
  html: html.replaceAll('{{code}}', code),
});

/** Sends a code from our own mailbox. `server` replaces its address in tests. */
export async function sendCodeEmail(password, to, code, server) {
  const transport = nodemailer.createTransport({
    host: 'smtp.titan.email',
    port: 465,
    secure: true,
    auth: { user: SENDER, pass: password },
    connectionTimeout: 10e3,
    greetingTimeout: 10e3,
    socketTimeout: 15e3,
    ...server,
  });
  try {
    await transport.sendMail(codeEmail(to, code));
  } finally {
    transport.close();
  }
}

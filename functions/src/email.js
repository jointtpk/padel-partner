import nodemailer from 'nodemailer';

// The mailbox at Hostinger (Titan) that codes come from. Its domain's SPF, DKIM
// and DMARC records cover mail sent this way, which keeps it out of spam.
const SENDER = 'codes@jointt.pk';
const SUPPORT = 'padel@jointt.pk';

const message = (code) => `Type ${code} in the app within 10 minutes to continue. See you on court!`;

/**
 * The email for a code, for nodemailer.
 *
 * It is this short on purpose. Gmail put longer versions from the same mailbox
 * in spam: the designed one with a picture and a button, and plain ones that
 * also had the usual safety and company lines. Before changing the words, send
 * the new ones from the mailbox to a Gmail address and see where they land.
 */
export const codeEmail = (to, code) => ({
  from: { name: 'Padel Partner', address: SENDER },
  // As an object, so that no address can be read as a list of several.
  to: { name: '', address: to },
  replyTo: SUPPORT,
  subject: 'Your Padel Partner sign-in',
  text: `${message(code)}\n`,
  html: `<p>${message(code)}</p>`,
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

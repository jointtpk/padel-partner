import nodemailer from 'nodemailer';

// The mailbox at Hostinger (Titan) that codes come from. Its domain's SPF, DKIM
// and DMARC records cover mail sent this way, which keeps it out of spam.
const SENDER = 'codes@jointt.pk';
const SUPPORT = 'padel@jointt.pk';

const SUBJECT = 'Your Padel Partner verification code';
const LABEL = 'Your Padel Partner verification code is:';
const NOTE = 'Enter it in the app within ten minutes to continue.';
const BYE = 'See you on court!';

const FONT = "font-family:'Helvetica Neue',Helvetica,Arial,sans-serif;";

/** The code is on its own, as live text and in one piece, so it's easy to copy. */
const html = (code) => `<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>${SUBJECT}</title></head>
<body style="margin:0;padding:0;background-color:#e9edff;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#e9edff"><tr><td align="center" style="padding:24px 12px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:480px;border-collapse:separate;">
<tr><td align="center" bgcolor="#06175c" style="padding:32px 20px;border-radius:20px 20px 0 0;">
<p style="margin:0 0 16px;${FONT}font-size:17px;line-height:24px;font-weight:bold;color:#ffffff;">${LABEL}</p>
<p style="margin:0;padding:16px 12px;background-color:#dfff3a;border-radius:14px;${FONT}font-size:44px;line-height:52px;font-weight:bold;color:#06175c;">${code}</p>
</td></tr>
<tr><td align="center" bgcolor="#ffffff" style="padding:24px 24px 28px;border-radius:0 0 20px 20px;">
<p style="margin:0;${FONT}font-size:16px;line-height:24px;color:#0a1238;">${NOTE}</p>
<p style="margin:4px 0 0;${FONT}font-size:16px;line-height:24px;color:#0a1238;">${BYE}</p>
<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin-top:22px;"><tr>
<td width="24"><div style="width:24px;height:24px;border-radius:12px;background-color:#dfff3a;background-image:radial-gradient(circle at 105% 5%,transparent 10px,#0b2fbf 10.5px,#0b2fbf 12px,transparent 12.5px),radial-gradient(circle at -5% 95%,transparent 10px,#0b2fbf 10.5px,#0b2fbf 12px,transparent 12.5px);"></div></td>
<td style="padding-left:9px;${FONT}font-size:18px;line-height:24px;font-weight:bold;color:#0b2fbf;">padel partner</td>
</tr></table>
</td></tr>
</table>
</td></tr></table>
</body>
</html>
`;

/**
 * The email for a code, for nodemailer.
 *
 * Gmail and Apple Mail offer to copy or fill in a code when they recognise one,
 * so the subject and the first line say "verification code", the code has a line
 * to itself, and there is no other number, link or picture.
 *
 * It is this short on purpose. Gmail put longer versions from the same mailbox
 * in spam: one with a picture and a button, and plain ones that also had the
 * usual safety and company lines. Before changing it, send the new version from
 * the mailbox to a Gmail address and see where it lands.
 */
export const codeEmail = (to, code) => ({
  from: { name: 'Padel Partner', address: SENDER },
  // As an object, so that no address can be read as a list of several.
  to: { name: '', address: to },
  replyTo: SUPPORT,
  subject: SUBJECT,
  text: `${LABEL}\n\n${code}\n\n${NOTE} ${BYE}\n`,
  html: html(code),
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

import nodemailer from 'nodemailer';

// The mailbox at Hostinger (Titan) that codes come from. Its domain's SPF, DKIM
// and DMARC records cover mail sent this way, which keeps it out of spam.
const SENDER = 'codes@jointt.pk';
const SUPPORT = 'padel@jointt.pk';

const SUBJECT = 'Your Padel Partner verification code';
const LABEL = 'Your Padel Partner verification code is:';
const PREHEADER = 'Enter it in the app within 10 minutes.';
const VALID = 'This code is valid for 10 minutes and can only be used once.';
const PRIVATE = "Don't share this code with anyone. We'll never ask for it by phone or email.";
const IGNORE = "If you didn't request this code, you can ignore this email.";
const HELP = `Need help? ${SUPPORT}`;

const text = (code) => `${LABEL} ${code}

${VALID}

${PRIVATE}

${IGNORE}

Padel Partner
${HELP}
`;

const FONT = "font-family:'Helvetica Neue',Helvetica,Arial,sans-serif;";
const line = (words, style = 'font-size:16px;line-height:24px;color:#0a1238;') =>
  `<p class="ink" style="margin:0 0 14px;${FONT}${style}">${words}</p>`;

/**
 * The code is live text in one element, straight after its label. The gaps
 * between digits are CSS, so a copied code has no spaces in it. The left
 * padding balances the gap that letter-spacing leaves after the last digit.
 */
const html = (code) => `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<meta name="supported-color-schemes" content="light dark">
<title>${SUBJECT}</title>
<style>
:root { color-scheme: light dark; supported-color-schemes: light dark; }
@media (prefers-color-scheme: dark) {
  .page { background-color: #050b26 !important; }
  .card { background-color: #111b45 !important; }
  .ink { color: #eef1ff !important; }
}
</style>
</head>
<body class="page" style="margin:0;padding:0;background-color:#e9edff;">
<div style="display:none;max-height:0;overflow:hidden;font-size:1px;line-height:1px;color:#e9edff;opacity:0;">${PREHEADER}</div>
<table role="presentation" class="page" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#e9edff" style="background-color:#e9edff;"><tr><td align="center" style="padding:24px 12px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:480px;border-collapse:separate;">
<tr><td align="center" bgcolor="#06175c" style="padding:32px 20px;background-color:#06175c;border-radius:20px 20px 0 0;">
<p style="margin:0 0 16px;${FONT}font-size:17px;line-height:24px;font-weight:bold;color:#ffffff;">${LABEL}</p>
<p style="margin:0;padding:16px 6px 16px 12px;background-color:#dfff3a;border-radius:14px;${FONT}font-size:42px;line-height:52px;font-weight:bold;letter-spacing:6px;color:#06175c;">${code}</p>
</td></tr>
<tr><td class="card" align="center" bgcolor="#ffffff" style="padding:26px 24px 28px;background-color:#ffffff;border-radius:0 0 20px 20px;">
${line(VALID)}
${line(PRIVATE)}
${line(IGNORE)}
${line('See you on court!', 'font-size:16px;line-height:24px;font-weight:bold;color:#0a1238;')}
<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:22px 0 10px;"><tr>
<td width="24"><div style="width:24px;height:24px;border-radius:12px;background-color:#dfff3a;background-image:radial-gradient(circle at 105% 5%,transparent 10px,#0b2fbf 10.5px,#0b2fbf 12px,transparent 12.5px),radial-gradient(circle at -5% 95%,transparent 10px,#0b2fbf 10.5px,#0b2fbf 12px,transparent 12.5px);"></div></td>
<td class="ink" style="padding-left:9px;${FONT}font-size:18px;line-height:24px;font-weight:bold;color:#0b2fbf;">padel partner</td>
</tr></table>
<p class="ink" style="margin:0;${FONT}font-size:14px;line-height:20px;color:#4a5378;">${HELP}</p>
</td></tr>
</table>
</td></tr></table>
</body>
</html>
`;

/**
 * The email for a code, for nodemailer, which sends `text` and `html` together
 * as multipart/alternative, plain text first.
 *
 * Gmail and Apple Mail offer to copy or fill in a code when they recognise one,
 * so the subject and first line say "verification code", the code is next to
 * them, and the only other number is how long it lasts. No links or pictures.
 *
 * Gmail has put longer versions from this mailbox in spam, including ones with
 * safety lines like these. After any change, send the new version from the
 * mailbox to a Gmail address and see where it lands before deploying.
 */
export const codeEmail = (to, code) => ({
  from: { name: 'Padel Partner', address: SENDER },
  // As an object, so that no address can be read as a list of several.
  to: { name: '', address: to },
  replyTo: SUPPORT,
  subject: SUBJECT,
  text: text(code),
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

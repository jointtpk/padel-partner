/** Sends a code with EmailJS, using the account's private key. */
export async function sendCodeEmail(privateKey, to, code) {
  const res = await fetch('https://api.emailjs.com/api/v1.0/email/send', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      service_id: 'service_bcef5el',
      template_id: 'template_t8kcckn',
      user_id: 'kR6IKxVw7eNevwFaV',
      accessToken: privateKey,
      template_params: { to_email: to, code },
    }),
    signal: AbortSignal.timeout(15e3),
  });
  if (!res.ok) {
    throw new Error(`EmailJS answered ${res.status}: ${(await res.text()).slice(0, 200)}`);
  }
}

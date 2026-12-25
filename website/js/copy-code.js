/* The link in a sign-in email opens /code.html#<code>. Phones with the app open
 * it there instead; this page is for everyone else. Browsers don't send what
 * follows the # to the server, and it leaves the address bar here straight
 * away. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const code = location.hash.slice(1);
  if (location.hash) history.replaceState(null, '', location.pathname);
  if (!/^\d{4,8}$/.test(code)) return; // the page says to use the email's link

  const box = $('code'), status = $('status'), copy = $('copy'), open = $('open');
  box.textContent = code;
  box.hidden = copy.hidden = false;
  status.textContent = 'Copy it, then paste it in the app.';

  // Opens the app with the code filled in. Versions before 15 only come back to
  // the front, on the screen they were on, so the code is copied as well.
  if (/Android/.test(navigator.userAgent)) {
    open.href = `intent://code?c=${code}#Intent;scheme=padelpartner;package=pk.jointt.padelpartner;end`;
  } else if (/iPad|iPhone|iPod/.test(navigator.userAgent)
      || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1)) {
    open.href = `padelpartner://code?c=${code}`;
  }
  if (!open.href.endsWith('/index.html')) {
    open.hidden = false;
    open.addEventListener('click', () => { navigator.clipboard?.writeText(code).catch(() => {}); });
    status.textContent = 'Open the app to fill it in, or copy it and paste it there.';
  }

  copy.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(code);
    } catch {
      getSelection().selectAllChildren(box);
      status.textContent = 'Your browser blocked copying. The code is selected, so copy it from there.';
      return;
    }
    copy.textContent = 'Copied';
    status.textContent = 'Now go back to the app and paste it.';
  });
})();

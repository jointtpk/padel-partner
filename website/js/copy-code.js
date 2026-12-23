/* The verification email's "Copy code" button opens /code.html#<code>. Browsers
 * don't send what follows the # to the server, and it leaves the address bar
 * here straight away. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const code = location.hash.slice(1);
  if (location.hash) history.replaceState(null, '', location.pathname);
  if (!/^\d{4,8}$/.test(code)) return; // the page says to use the email's button

  const box = $('code'), status = $('status'), copy = $('copy'), open = $('open');
  box.textContent = code;
  box.hidden = copy.hidden = false;
  status.textContent = 'Copy it, then paste it in the app.';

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

    // Brings the app back to the front on the screen it was on
    if (/Android/.test(navigator.userAgent)) {
      open.href = 'intent://open#Intent;scheme=padelpartner;package=pk.jointt.padelpartner;end';
    } else if (/iPad|iPhone|iPod/.test(navigator.userAgent)
        || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1)) {
      open.href = 'padelpartner://open';
    } else return;
    open.hidden = false;
  });
})();

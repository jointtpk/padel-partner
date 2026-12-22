/* Shared game links look like /g/<game id>. This opens that game in the app. */
(() => {
  'use strict';
  const status = document.getElementById('status'), open = document.getElementById('open');
  const match = location.pathname.match(/^\/g\/([^/?#]+)/);
  let id = '';
  try { id = match ? decodeURIComponent(match[1]) : ''; } catch { /* badly encoded link */ }
  if (!id) {
    status.textContent = 'This game link is not complete. Ask for it again, or see what the app does.';
    open.textContent = 'Go to the home page';
    return;
  }
  const link = 'padelpartner://join?id=' + encodeURIComponent(id);
  open.href = link;
  const timer = setTimeout(() => { status.textContent = 'If the app didn’t open, tap the button below.'; }, 1800);
  const opened = () => clearTimeout(timer);
  document.addEventListener('visibilitychange', () => { if (document.hidden) opened(); });
  addEventListener('pagehide', opened);
  setTimeout(() => {
    if (/iPad|iPhone|iPod/.test(navigator.userAgent)) { location.href = link; return; }
    // Android in-app browsers (WhatsApp, Instagram) accept a hidden frame more often
    const f = document.createElement('iframe'); f.hidden = true; f.src = link; document.body.append(f);
    setTimeout(() => { location.href = link; }, 250);
  }, 80);
})();

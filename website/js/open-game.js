/* Shared links look like /g/<game id> or /t/<tournament id>?code=<invite code>.
 * This opens the game or tournament in the app. */
(() => {
  'use strict';
  const status = document.getElementById('status'), open = document.getElementById('open');
  const tournament = location.pathname.startsWith('/t/');
  const match = location.pathname.match(/^\/[gt]\/([^/?#]+)/);
  let id = '';
  try { id = match ? decodeURIComponent(match[1]) : ''; } catch { /* badly encoded link */ }
  if (!id) {
    status.textContent = 'This link is not complete. Ask for it again, or see what the app does.';
    open.textContent = 'Go to the home page';
    return;
  }
  const code = new URLSearchParams(location.search).get('code');
  const link = tournament
    ? 'padelpartner://tournament?id=' + encodeURIComponent(id) + (code ? '&code=' + encodeURIComponent(code) : '')
    : 'padelpartner://join?id=' + encodeURIComponent(id);
  if (tournament) {
    document.title = 'Padel tournament · Padel Partner';
    document.querySelector('h1').textContent = 'You’re invited to a tournament';
    status.textContent = 'Opening the tournament in Padel Partner…';
  }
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

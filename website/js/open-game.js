/* Shared game links look like /g/<game id>. Phones with the app open them there
 * directly. Everyone else lands here: show the game and how to join it. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const status = $('status'), open = $('open');
  const match = location.pathname.match(/^\/g\/([^/?#]+)/);
  let id = '';
  try { id = match ? decodeURIComponent(match[1]) : ''; } catch { /* badly encoded link */ }
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(id)) {
    status.textContent = 'This game link is not complete. Ask for it again, or see what the app does.';
    open.textContent = 'Go to the home page';
    return;
  }

  const android = /Android/.test(navigator.userAgent);
  const ios = /iPad|iPhone|iPod/.test(navigator.userAgent)
    || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1);
  if (android) {
    // Comes back to this page, instead of an error, when the app isn't installed
    open.href = `intent://join?id=${id}#Intent;scheme=padelpartner;package=pk.jointt.padelpartner;`
      + `S.browser_fallback_url=${encodeURIComponent(location.origin + location.pathname)};end`;
  } else if (ios) {
    open.href = `padelpartner://join?id=${id}`;
  } else {
    open.hidden = true; // there is no computer version of the app
  }
  const how = android || ios
    ? 'Open it in the app to join.'
    : 'To join, open this link on a phone with Padel Partner installed.';
  status.textContent = how;

  const row = (term, value) => {
    if (!value) return;
    const dt = document.createElement('dt'), dd = document.createElement('dd');
    dt.textContent = term; dd.textContent = value;
    $('facts').append(dt, dd);
  };
  const show = (g) => {
    $('club').textContent = g.club;
    $('place').textContent = [g.area, g.court].filter(Boolean).join(' · ');
    const posted = g.postedAt && new Date(g.postedAt)
      .toLocaleDateString('en-GB', { day: 'numeric', month: 'long', timeZone: 'Asia/Karachi' });
    row('When', `${g.when}, ${g.time}`);
    if (/^(today|tomorrow)$/i.test(g.when) && posted) row('Posted on', posted);
    row('Length', g.duration);
    row('Level', g.level);
    row('Price', `Rs ${Number(g.price).toLocaleString('en-US')} per head`);
    row('Players', g.spots > 0 ? `${g.spots} of ${g.total} spots open` : 'Full');
    $('game').hidden = false;
    document.title = `Padel at ${g.club} · Padel Partner`;
    if (!(g.spots > 0)) status.textContent = 'This game is full right now.';
  };
  fetch(`/api/game/${id}`).then(async (res) => {
    if (res.status === 404) {
      $('title').textContent = 'This game is no longer on';
      status.textContent = 'The host may have cancelled it. You can find other games in the app.';
      open.hidden = true;
    } else if (res.ok) show(await res.json());
  }).catch(() => { /* offline: the page still says how to open the game */ });
})();

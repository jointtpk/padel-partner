/* Shared links look like /g/<game id> or /t/<tournament id>?code=<invite code>.
 * Phones with the app open them there directly. Everyone else lands here: show
 * the game, or say it's a tournament, and how to join. scoreboard.js then shows
 * a tournament's scores if they are on the web. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const status = $('status'), open = $('open');
  const match = location.pathname.match(/^\/[gt]\/([^/?#]+)/);
  const tournament = location.pathname.startsWith('/t/');
  let id = '';
  try { id = match ? decodeURIComponent(match[1]) : ''; } catch { /* badly encoded link */ }
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(id)) {
    status.textContent = 'This link is not complete. Ask for it again, or see what the app does.';
    open.textContent = 'Go to the home page';
    return;
  }

  const code = new URLSearchParams(location.search).get('code') ?? '';
  const target = tournament
    ? `tournament?id=${id}${/^[A-Za-z0-9]{1,20}$/.test(code) ? `&code=${code}` : ''}`
    : `join?id=${id}`;

  const android = /Android/.test(navigator.userAgent);
  const ios = /iPad|iPhone|iPod/.test(navigator.userAgent)
    || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1);
  if (android) {
    // Comes back to this page, instead of an error, when the app isn't installed
    open.href = `intent://${target}#Intent;scheme=padelpartner;package=pk.jointt.padelpartner;`
      + `S.browser_fallback_url=${encodeURIComponent(location.origin + location.pathname + location.search)};end`;
  } else if (ios) {
    open.href = `padelpartner://${target}`;
  } else {
    open.hidden = true; // there is no computer version of the app
  }
  const how = android || ios
    ? `Open it in the app to ${tournament ? 'enter or follow the scores' : 'join'}.`
    : `To ${tournament ? 'enter or follow the scores' : 'join'}, open this link on a phone with Padel Partner installed.`;
  status.textContent = how;
  if (tournament) {
    document.title = 'Padel tournament · Padel Partner';
    return;
  }

  const row = (term, value) => {
    if (!value) return;
    const dt = document.createElement('dt'), dd = document.createElement('dd');
    dt.textContent = term; dd.textContent = value;
    $('facts').append(dt, dd);
  };
  const maps = 'https://www.google.com/maps/';
  /* The host's own map link or pin. Without either, the best there is to offer
   * is a search for the club by name, which may not find it. */
  const showMap = ({ mapLink, pin, club, area }) => {
    const spot = pin && encodeURIComponent(`${pin.lat},${pin.lng}`);
    if (mapLink || spot) $('map').href = mapLink || `${maps}search/?api=1&query=${spot}`;
    else {
      $('map').href = `${maps}search/?api=1&query=${encodeURIComponent([club, area, 'Pakistan'].filter(Boolean).join(', '))}`;
      $('map').textContent = 'Search on Google Maps';
    }
    $('directions').hidden = !spot; // a map link has its own directions button
    if (spot) $('directions').href = `${maps}dir/?api=1&destination=${spot}`;
    else if (mapLink) $('map').textContent = 'Map and directions';
  };
  const show = (g) => {
    $('club').textContent = g.club;
    $('place').textContent = g.court;
    $('area').textContent = g.area || g.club;
    showMap(g);
    const day = (iso, more) => new Date(iso)
      .toLocaleDateString('en-GB', { day: 'numeric', month: 'long', timeZone: 'Asia/Karachi', ...more });
    if (g.startsAt) row('When', `${day(g.startsAt, { weekday: 'long' })}, ${g.time}`);
    else {
      // Made by an older app version, which only has the day as the host picked it
      row('When', `${g.when}, ${g.time}`);
      if (/^(today|tomorrow)$/i.test(g.when) && g.postedAt) row('Posted on', day(g.postedAt));
    }
    row('Length', g.duration);
    row('Level', g.level);
    row('Price', `Rs ${Number(g.price).toLocaleString('en-US')} per head`);
    const started = g.startsAt && new Date(g.startsAt) <= new Date();
    if (!started) row('Players', g.spots > 0 ? `${g.spots} of ${g.total} spots open` : 'Full');
    $('game').hidden = false;
    document.title = `Padel at ${g.club} · Padel Partner`;
    if (started) {
      $('title').textContent = 'This game has already started';
      status.textContent = 'You can no longer join it. You can find other games in the app.';
      open.hidden = true;
    } else if (!(g.spots > 0)) status.textContent = 'This game is full right now.';
  };
  fetch(`/api/game/${id}`).then(async (res) => {
    if (res.status === 404) {
      $('title').textContent = 'This game is no longer on';
      status.textContent = 'The host may have cancelled it. You can find other games in the app.';
      open.hidden = true;
    } else if (res.ok) show(await res.json());
  }).catch(() => { /* offline: the page still says how to open the game */ });
})();

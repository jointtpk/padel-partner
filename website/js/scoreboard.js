/* The live scoreboard at /t/<tournament id>. The server only answers when the
 * organiser put the scores on the web; otherwise the page stays what
 * open-game.js made of it, an invitation to open the tournament in the app.
 *
 * With ?tv it fills a TV or projector instead and changes slides by itself.
 * Written without the newest JavaScript, because browsers in TVs are old. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  let id = '';
  try { id = decodeURIComponent((location.pathname.match(/^\/t\/([^/?#]+)/) || [])[1] || ''); } catch { /* badly encoded link */ }
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(id)) return;

  /** An element with a class and children, which are text or elements. */
  const el = (tag, name, ...children) => {
    const e = document.createElement(tag);
    if (name) e.className = name;
    e.append(...children.filter((c) => c || c === ''));
    return e;
  };
  const fill = (e, children) => {
    e.textContent = '';
    e.append(...children.filter(Boolean));
  };
  const hidden = (text) => el('span', 'sr', text);
  const zone = { timeZone: 'Asia/Karachi' };
  const time = (iso) => new Date(iso).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', ...zone });
  const day = (iso) => new Date(iso).toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', ...zone });
  const date = (d) => new Date(`${d}T12:00:00Z`).toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' });
  const dates = (a, b) => {
    if (a === b) return date(a);
    const [d, m] = date(a).split(' ');
    const from = a.slice(0, 7) === b.slice(0, 7) ? d : a.slice(0, 4) === b.slice(0, 4) ? `${d} ${m}` : date(a);
    return `${from} to ${date(b)}`;
  };
  const signed = (n) => (n > 0 ? `+${n}` : `${n}`);

  let last = null; // what is on the page now, to see which points are new

  function match(m, big) {
    const was = last && last.matches.find((x) => x.title === m.title && x.index === m.index && x.round === m.round
      && x.teams.join() === m.teams.join());
    const line = (i) => {
      const other = 1 - i, lost = m.winner === other;
      return el('div', `side${lost || !m.known[i] ? ' dim' : ''}${m.winner === i ? ' won' : ''}`,
        el('span', 'team', m.teams[i], m.winner === i && hidden(', winner')),
        ...m.sets.map((s, n) => el('span', `set${s[i] > s[other] ? ' up' : ''}`, hidden(`set ${n + 1}: `), `${s[i]}`)),
        m.points && el('span', `point${was && was.points && was.points[i] !== m.points[i] ? ' new' : ''}`, hidden('points: '), m.points[i]));
    };
    const note = m.result === 'walkover' ? 'Walkover' : m.result === 'retired' ? 'Retired' : null;
    return el('article', `match${big ? ' big' : ''}`,
      el('p', 'about', [m.title, big ? null : time(m.startsAt), `Court ${m.court}`, note].filter(Boolean).join(' · '),
        m.live && el('b', 'live', 'Live')),
      line(0), line(1),
      big && el('p', 'note', m.note || (m.points ? `Set ${m.sets.length}` : 'Waiting for the result')));
  }

  const section = (title, ...children) => el('section', '', el('h2', '', title), ...children);

  function table({ title, through, rows }) {
    const row = (tag, cells, name) => el('tr', name, ...cells.map((c) => el(tag, '', c)));
    return el('div', 'table', el('table', '',
      el('caption', '', title),
      el('thead', '', row('th', ['', 'Team', 'Played', 'Won', 'Lost', 'Sets', 'Games'])),
      el('tbody', '', ...rows.map((r, i) =>
        row('td', [`${i + 1}`, r.team, `${r.played}`, `${r.won}`, `${r.lost}`, signed(r.sets), signed(r.games)],
          i < through ? 'through' : '')))));
  }

  function bracket(t, from = 1) {
    const columns = [];
    for (let round = from; round <= t.rounds; round++) {
      const games = t.matches.filter((m) => m.round === round).sort((x, y) => x.index - y.index);
      if (games.length) {
        columns.push(el('div', 'round', el('h3', '', games[0].title.replace(/ \d+$/, '')),
          el('div', 'games', ...games.map((m) => match(m)))));
      }
    }
    const all = el('div', 'bracket', ...columns);
    all.tabIndex = 0; // so that it scrolls with the keyboard
    all.setAttribute('role', 'group');
    all.setAttribute('aria-label', 'Knockout');
    return all;
  }

  function show(t) {
    const live = t.matches.filter((m) => m.live);
    $('state').textContent = { registration: 'Registration', live: live.length ? 'Live now' : 'On now', finished: 'Finished', cancelled: 'Cancelled' }[t.status];
    $('state').classList.toggle('hot', live.length > 0);
    $('name').textContent = t.name;
    $('where').textContent = `${t.place} · ${dates(t.startsOn, t.endsOn)}`;
    $('champion').hidden = !t.champion;
    $('champion').textContent = `Champions: ${t.champion}`;
    $('tv-link').hidden = !t.matches.length;
    document.title = `${t.name} · Live scores · Padel Partner`;

    const days = new Map();
    for (const m of t.matches.filter((x) => !x.live)) {
      const d = day(m.startsAt);
      days.set(d, [...(days.get(d) || []), m]);
    }
    const old = document.querySelector('#scores .bracket'), scrolled = old ? old.scrollLeft : 0;
    fill($('scores'), [
      live.length && section('On court now', el('div', 'grid big', ...live.map((m) => match(m, true)))),
      !t.matches.length && section('Teams',
        t.teams.length ? el('ul', 'teams', ...t.teams.map((n) => el('li', '', n))) : el('p', '', 'No teams yet.'),
        t.status === 'registration' && el('p', 'later', 'The matches show here once the draw is made.')),
      t.rounds > 0 && section('Knockout', bracket(t)),
      t.standings.length && section(t.standings.length > 1 ? 'Groups' : 'Standings', el('div', 'grid', ...t.standings.map(table))),
      ...[...days].map(([title, list]) => section(title, el('div', 'grid', ...list.map((m) => match(m))))),
    ]);
    const again = document.querySelector('#scores .bracket');
    if (again) again.scrollLeft = scrolled;
    $('invite').hidden = true;
    $('board').hidden = false;
  }

  /* ---------- on a TV ---------- */

  const params = new URLSearchParams(location.search);
  let tv = params.has('tv');
  const pages = (list, size) => {
    const out = [];
    for (let i = 0; i < list.length; i += size) out.push(list.slice(i, i + size));
    return out;
  };

  /** What takes turns on the screen: a key, a title, what to show and for how
   *  many seconds. */
  function slidesOf(t) {
    const cards = (list) => el('div', `tv-cards${list.length > 4 ? '' : ' few'}`, ...list.map((m) => match(m)));
    const slides = (key, title, groups, show, seconds = 12) => groups.map((group, i) =>
      ({ key: `${key}${i}`, title, show: () => show(group), seconds }));

    const live = slides('live', 'On court now', pages(t.matches.filter((m) => m.live), 4),
      (list) => el('div', `tv-live n${list.length}`, ...list.map((m) => match(m, true))), 20);

    const rest = [];
    if (t.champion) {
      const cup = el('img');
      cup.src = '/img/trophy.webp';
      cup.alt = '';
      rest.push({ key: 'champion', title: 'Champions', seconds: 15, show: () => el('div', 'tv-champion', cup, el('p', '', t.champion)) });
    }
    if (t.rounds > 0) {
      // Four matches fit above each other, so larger rounds have slides of
      // their own while they are played.
      const inRound = (r) => t.matches.filter((m) => m.round === r).sort((x, y) => x.index - y.index);
      let from = 1;
      for (; inRound(from).length > 4; from++) {
        const games = inRound(from);
        if (games.some((m) => !m.result && m.known[0] && m.known[1])) {
          rest.push(...slides(`round${from}-`, games[0].title.replace(/ \d+$/, ''), pages(games, 6), cards));
        }
      }
      // A tournament of two teams is all on the other slides.
      if (t.rounds > 1) rest.push({ key: 'knockout', title: 'Knockout', seconds: 15, show: () => bracket(t, from) });
    }
    rest.push(...slides('table', t.standings.length > 1 ? 'Groups' : 'Standings', pages(t.standings, 2),
      (list) => el('div', `tv-tables n${list.length}${list.some((x) => x.rows.length > 8) ? '' : ' few'}`, ...list.map(table)), 15));
    rest.push(...slides('next', 'Next matches', pages(t.matches.filter((m) => !m.live && !m.result && m.known[0] && m.known[1]).slice(0, 6), 6), cards));
    rest.push(...slides('results', 'Latest results', pages(t.matches.filter((m) => m.result).reverse().slice(0, 6), 6), cards));
    if (!t.matches.length) {
      rest.push(...slides('teams', 'Teams', pages(t.teams, 24), (list) => el('ul', 'teams', ...list.map((n) => el('li', '', n)))));
    }
    // Live matches come back after every other slide.
    if (!live.length) return rest;
    if (!rest.length) return live;
    return [].concat(...rest.map((slide, i) => [...live.map((l) => ({ ...l, key: `${l.key}-${i}` })), slide]));
  }

  let slides = [], at = 0, turn;
  function showSlide(move) {
    const slide = slides[at];
    $('tv-title').textContent = slide ? slide.title : 'The matches show here once the draw is made.';
    const now = el('div', `tv-slide${move ? ' enter' : ''}`, slide && slide.show());
    fill($('tv-body'), [now]);
    if (!move) return;
    clearTimeout(turn);
    if (slides.length > 1) turn = setTimeout(() => step(1), slide.seconds * 1000);
  }
  function step(by) {
    at = (at + by + slides.length) % (slides.length || 1);
    showSlide(true);
  }

  function showTv(t) {
    const before = slides[at];
    slides = slidesOf(t);
    const same = before ? slides.findIndex((s) => s.key === before.key) : -1;
    // A match that has just started comes on at once.
    const count = (x) => (x ? x.matches.filter((m) => m.live).length : 0);
    const started = count(t) > count(last);
    at = same < 0 || started ? 0 : same;
    $('tv-name').textContent = t.name;
    $('tv').hidden = false;
    document.documentElement.classList.add('on-tv');
    showSlide(same < 0 || started);
  }

  function fit() {
    // Laid out for 1280 by 720, and made as large as the screen allows.
    const scale = Math.min(innerWidth / 1280, innerHeight / 720);
    $('tv-stage').style.transform = `translate(-50%, -50%) scale(${scale})`;
  }
  const clock = () => { $('tv-clock').textContent = time(Date.now()); };

  let idle, awake;
  function stir() { // the buttons and the pointer go away when nobody uses them
    $('tv').classList.remove('idle');
    clearTimeout(idle);
    idle = setTimeout(() => $('tv').classList.add('idle'), 4000);
  }
  function stayAwake() {
    if (navigator.wakeLock && !document.hidden) navigator.wakeLock.request('screen').then((lock) => { awake = lock; }, () => { /* the screen may sleep */ });
  }
  const full = () => {
    const page = document.documentElement;
    if (page.requestFullscreen) page.requestFullscreen().catch(() => { /* not allowed here */ });
  };

  let ready = false;
  function startTv() {
    tv = true;
    fit(); clock(); stir(); stayAwake();
    if (last) {
      slides = [];
      showTv(last);
    }
    if (ready) return;
    ready = true;
    addEventListener('resize', () => tv && fit());
    setInterval(clock, 5000);
    $('tv').addEventListener('mousemove', stir);
    addEventListener('keydown', (e) => {
      if (!tv) return;
      stir();
      if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') step(e.key === 'ArrowRight' ? 1 : -1);
    });
    document.addEventListener('visibilitychange', () => tv && stayAwake());
  }
  function stopTv() {
    tv = false;
    clearTimeout(turn);
    if (awake) awake.release();
    if (document.fullscreenElement) document.exitFullscreen();
    document.documentElement.classList.remove('on-tv');
    $('tv').hidden = true;
    history.replaceState(null, '', location.pathname);
  }
  $('tv-link').addEventListener('click', () => {
    history.replaceState(null, '', `${location.pathname}?tv`); // so that reloading stays here
    full();
    startTv();
  });
  $('tv-full').addEventListener('click', full);
  $('tv-close').addEventListener('click', stopTv);

  /* ---------- keeping up to date ---------- */

  let shown = '', timer;
  async function refresh() {
    clearTimeout(timer);
    let wait = 10;
    try {
      const res = await fetch(`/api/tournament/${id}`);
      if (res.status === 404) {
        if (last) location.reload(); // the organiser took the scores off the web
        // Nobody reloads a TV when they come back on.
        if (tv) timer = setTimeout(refresh, 60000);
        return;
      }
      if (!res.ok) throw new Error(res.status);
      const text = await res.text();
      const t = JSON.parse(text);
      if (text !== shown) {
        show(t);
        if (tv) showTv(t);
      }
      shown = text;
      last = t;
      $('tv-offline').hidden = true;
      if (t.status !== 'live') wait = 60;
      $('updated').textContent = t.status === 'live' ? 'Updates by itself' : '';
    } catch {
      $('updated').textContent = 'No connection. Trying again.';
      $('tv-offline').hidden = false;
    }
    if (!document.hidden) timer = setTimeout(refresh, wait * 1000);
  }
  document.addEventListener('visibilitychange', () => (document.hidden ? clearTimeout(timer) : refresh()));

  // The same button as on the invitation, which open-game.js set up.
  $('open-too').href = $('open').href;
  if ($('open').hidden) $('open-too').textContent = 'Get the app';
  // Opened from inside the app, which has no use for a button to itself.
  if (params.has('preview')) document.querySelector('.board-app').hidden = true;
  if (tv) startTv();
  refresh();
})();

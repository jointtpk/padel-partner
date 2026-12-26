/* The live scoreboard at /t/<tournament id>. The server only answers when the
 * organiser put the scores on the web; otherwise the page stays what
 * open-game.js made of it, an invitation to open the tournament in the app. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  let id = '';
  try { id = decodeURIComponent(location.pathname.match(/^\/t\/([^/?#]+)/)?.[1] ?? ''); } catch { /* badly encoded link */ }
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(id)) return;

  /** An element with a class and children, which are text or elements. */
  const el = (tag, name, ...children) => {
    const e = document.createElement(tag);
    if (name) e.className = name;
    e.append(...children.filter((c) => c != null && c !== false));
    return e;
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
    const was = last?.matches.find((x) => x.title === m.title && x.index === m.index && x.round === m.round
      && x.teams.join() === m.teams.join());
    const line = (i) => {
      const other = 1 - i, lost = m.winner === other;
      return el('div', `side${lost || !m.known[i] ? ' dim' : ''}${m.winner === i ? ' won' : ''}`,
        el('span', 'team', m.teams[i], m.winner === i && hidden(', winner')),
        ...m.sets.map((s, n) => el('span', `set${s[i] > s[other] ? ' up' : ''}`, hidden(`set ${n + 1}: `), `${s[i]}`)),
        m.points && el('span', `point${was?.points && was.points[i] !== m.points[i] ? ' new' : ''}`, hidden('points: '), m.points[i]));
    };
    const note = m.result === 'walkover' ? 'Walkover' : m.result === 'retired' ? 'Retired' : null;
    return el('article', `match${big ? ' big' : ''}`,
      el('p', 'about', [m.title, big ? null : time(m.startsAt), `Court ${m.court}`, note].filter(Boolean).join(' · '),
        m.live && el('b', 'live', 'Live')),
      line(0), line(1),
      big && el('p', 'note', m.note ?? (m.points ? `Set ${m.sets.length}` : 'Waiting for the result')));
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

  function bracket(t) {
    const columns = [];
    for (let round = 1; round <= t.rounds; round++) {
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
    document.title = `${t.name} · Live scores · Padel Partner`;

    const days = new Map();
    for (const m of t.matches.filter((x) => !x.live)) {
      const d = day(m.startsAt);
      days.set(d, [...(days.get(d) ?? []), m]);
    }
    const scrolled = document.querySelector('.bracket')?.scrollLeft ?? 0;
    $('scores').replaceChildren(...[
      live.length && section('On court now', el('div', 'grid big', ...live.map((m) => match(m, true)))),
      !t.matches.length && section('Teams',
        t.teams.length ? el('ul', 'teams', ...t.teams.map((n) => el('li', '', n))) : el('p', '', 'No teams yet.'),
        t.status === 'registration' && el('p', 'later', 'The matches show here once the draw is made.')),
      t.rounds > 0 && section('Knockout', bracket(t)),
      t.standings.length && section(t.standings.length > 1 ? 'Groups' : 'Standings', el('div', 'grid', ...t.standings.map(table))),
      ...[...days].map(([title, list]) => section(title, el('div', 'grid', ...list.map((m) => match(m))))),
    ].filter(Boolean));
    const again = document.querySelector('.bracket');
    if (again) again.scrollLeft = scrolled;
    $('invite').hidden = true;
    $('board').hidden = false;
  }

  let shown = '', timer;
  async function refresh() {
    clearTimeout(timer);
    let wait = 10;
    try {
      const res = await fetch(`/api/tournament/${id}`);
      if (res.status === 404) {
        if (last) location.reload(); // the organiser took the scores off the web
        return;
      }
      if (!res.ok) throw new Error(res.status);
      const text = await res.text();
      const t = JSON.parse(text);
      if (text !== shown) show(t);
      shown = text;
      last = t;
      if (t.status !== 'live') wait = 60;
      $('updated').textContent = t.status === 'live' ? 'Updates by itself' : '';
    } catch {
      $('updated').textContent = 'No connection. Trying again.';
    }
    if (!document.hidden) timer = setTimeout(refresh, wait * 1000);
  }
  document.addEventListener('visibilitychange', () => (document.hidden ? clearTimeout(timer) : refresh()));

  // The same button as on the invitation, which open-game.js set up.
  $('open-too').href = $('open').href;
  if ($('open').hidden) $('open-too').textContent = 'Get the app';
  // Opened from inside the app, which has no use for a button to itself.
  if (new URLSearchParams(location.search).has('preview')) document.querySelector('.board-app').hidden = true;
  refresh();
})();

/* The scoreboard to try on the home page. The app's rules are in
 * lib/core/models/padel_score.dart; this plays the end of one match with a
 * golden point and a super tie-break. */
(() => {
  'use strict';
  const cup = document.querySelector('.cup');
  if (!cup) return;
  const $ = (s) => cup.querySelector(s), $$ = (s) => [...cup.querySelectorAll(s)];
  const teams = ['Ali & Sana', 'Hamza & Usman'];
  let points = []; // who won each point: 0 or 1

  function play() {
    const sets = [[6, 4]];
    let games = [5, 4], now = [2, 2], winner = null;
    const won = [1, 0];
    for (const s of points) {
      const o = 1 - s;
      now[s]++;
      const lead = now[s] - now[o];
      if (sets.length === 2) { // the super tie-break
        if (now[s] >= 10 && lead >= 2) { sets.push(now); winner = s; }
        continue;
      }
      const tieBreak = games[0] === 6 && games[1] === 6;
      if (tieBreak ? now[s] < 7 || lead < 2 : now[s] < 4) continue;
      games[s]++;
      now = [0, 0];
      if (games[s] === 7 || (games[s] === 6 && games[o] < 5)) {
        sets.push(games);
        games = [0, 0];
        if (++won[s] === 2) winner = s;
      }
    }
    if (winner !== null) return { sets, winner, call: null, note: `${teams[winner]} win` };
    if (sets.length === 2) return { sets: [...sets, now], winner, call: null, note: 'Super tie-break, first to 10' };
    const tieBreak = games[0] === 6 && games[1] === 6;
    return {
      sets: [...sets, games], winner,
      call: now.map((n) => (tieBreak ? `${n}` : ['0', '15', '30', '40'][n])),
      note: tieBreak ? 'Tie-break, first to 7' : now[0] === 3 && now[1] === 3 ? 'Golden point' : `Set ${sets.length + 1}`,
    };
  }

  const span = (name, label, text) => {
    const e = document.createElement('span'), sr = document.createElement('span');
    e.className = name;
    sr.className = 'sr';
    sr.textContent = label;
    e.append(sr, text);
    return e;
  };
  let before = play();
  function show() {
    const t = play();
    for (const box of $$('[data-sides]')) {
      box.replaceChildren(...teams.map((team, i) => {
        const line = document.createElement('div'), name = document.createElement('span');
        line.className = `side${t.winner === i ? ' won' : t.winner === null ? '' : ' dim'}`;
        name.className = 'team';
        name.textContent = team;
        line.append(name, ...t.sets.map((s, n) => span(`set${s[i] > s[1 - i] ? ' up' : ''}`, `set ${n + 1}: `, `${s[i]}`)));
        if (t.call) line.append(span(`point${before.call && before.call[i] !== t.call[i] ? ' new' : ''}`, 'points: ', t.call[i]));
        return line;
      }));
    }
    const over = t.winner !== null;
    $('[data-note]').textContent = t.note;
    $$('.about .live').forEach((e) => { e.hidden = over; });
    const finalist = $('[data-finalist]');
    finalist.classList.toggle('dim', !over);
    finalist.firstElementChild.textContent = over ? teams[t.winner] : 'Winner of semi-final 1';
    const again = $('[data-again]'), pad = $('.points'), had = pad.contains(document.activeElement) || document.activeElement === again;
    pad.hidden = over;
    again.hidden = !over;
    if (had && document.activeElement.closest('[hidden]')) (over ? again : pad.firstElementChild).focus();
    $('[data-undo]').disabled = !points.length;
    const last = t.sets[t.sets.length - 1];
    $('[data-said]').textContent = `${t.note}. ${teams.map((team, i) => `${team} ${last[i]}${t.call ? `, ${t.call[i]}` : ''}`).join('. ')}`;
    before = t;
  }
  $$('[data-point]').forEach((b) => b.addEventListener('click', () => { points.push(+b.dataset.point); show(); }));
  $('[data-undo]').addEventListener('click', () => { points.pop(); show(); });
  $('[data-again]').addEventListener('click', () => { points = []; show(); });

  const slides = $$('[data-slide]');
  const turn = () => { const on = $('[name=slide]:checked').value; slides.forEach((s) => { s.hidden = s.dataset.slide !== on; }); };
  $$('[name=slide]').forEach((i) => i.addEventListener('change', turn));
  turn(); // browsers can remember the choice when the page is reloaded
})();

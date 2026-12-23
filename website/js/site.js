(() => {
  'use strict';
  const root = document.documentElement;
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  root.classList.add('js');

  /* ---------- header ---------- */
  const head = $('.site-head'), menu = $('.menu-btn');
  if (head) {
    const tint = () => head.classList.toggle('solid', scrollY > 24);
    addEventListener('scroll', tint, { passive: true }); tint();
    const open = (on) => { head.classList.toggle('menu-open', on); menu.setAttribute('aria-expanded', on); menu.setAttribute('aria-label', on ? 'Close menu' : 'Open menu'); };
    menu.addEventListener('click', () => open(menu.getAttribute('aria-expanded') !== 'true'));
    head.addEventListener('keydown', (e) => { if (e.key === 'Escape') { open(false); menu.focus(); } });
    $$('.site-nav a').forEach((a) => a.addEventListener('click', () => open(false)));
    document.addEventListener('click', (e) => { if (!head.contains(e.target)) open(false); });
  }

  /* ---------- store buttons: links once js/config.js says a store is live ---------- */
  const { stores } = window.PADEL_PARTNER, note = $('[data-until-live]');
  $$('[data-store]').forEach((el) => {
    const store = stores[el.dataset.store];
    if (!store.live) {
      el.addEventListener('click', () => { note.textContent = `Padel Partner isn’t on ${store.name} yet. This button will open it there at launch.`; });
      return;
    }
    const a = document.createElement('a');
    a.className = el.className; a.href = store.url; a.append(...el.childNodes);
    el.replaceWith(a);
  });
  if (note && Object.values(stores).every((s) => s.live)) note.hidden = true;

  /* ---------- browse demo ---------- */
  const list = $('.browse #games');
  if (list) {
    const levels = { Rookie: '#b9e6ff', Amateur: '#c6ff9c', Regular: '#dfff3a', Pro: '#ffb020', Elite: '#ff8a70' };
    const games = [ // club, area, when, level, vibe, price per player, players in
      ['Seaview Padel', 'DHA Phase 8, Karachi', 'Today, 8:00 PM', 'Regular', 'Social', 1500, 3],
      ['Canal Court Club', 'Gulberg, Lahore', 'Tomorrow, 7:30 PM', 'Amateur', 'Social', 1200, 2],
      ['Margalla Padel', 'F-7, Islamabad', 'Saturday, 6:00 PM', 'Pro', 'Competitive', 1800, 3],
      ['First Serve Padel', 'Clifton, Karachi', 'Saturday, 10:00 AM', 'Rookie', 'Beginner-friendly', 1000, 1],
      ['Night Court', 'Johar Town, Lahore', 'Friday, 10:00 PM', 'Regular', 'Competitive', 1400, 2],
      ['Glasshouse Padel', 'E-11, Islamabad', 'Sunday, 9:00 AM', 'Amateur', 'Practice', 900, 2],
      ['The Back Glass', 'DHA Phase 6, Karachi', 'Sunday, 8:30 PM', 'Elite', 'Competitive', 2000, 3],
      ['Corner Court', 'Model Town, Lahore', 'Today, 6:30 PM', 'Rookie', 'Social', 1000, 2],
    ];
    const show = () => {
      const lv = $('[name=level]:checked').value, vb = $('[name=vibe]:checked').value;
      const hit = games.filter((g) => (lv === 'Any' || g[3] === lv) && (vb === 'Any' || g[4] === vb));
      $('#count').textContent = `${hit.length} ${hit.length === 1 ? 'game' : 'games'} found`;
      list.innerHTML = hit.length
        ? hit.map(([c, a, w, l, v, p, n]) => `<div class="game"><div><span class="pill lvl" style="--c:${levels[l]}">${l}</span><span class="pill ghost">${v}</span></div><b>${c}</b>${a}<br>${w}<div class="foot"><span>Rs ${p.toLocaleString('en-US')} per player</span><span class="pill">${4 - n} left</span></div></div>`).join('')
        : '<div class="none"><b>No sample game fits both</b>In the app you could host this one yourself.</div>';
    };
    $$('.browse input').forEach((i) => i.addEventListener('change', show)); show();
  }

  /* ---------- cost per player ---------- */
  const total = $('#total');
  if (total) {
    const rs = (n) => 'Rs ' + Math.round(n).toLocaleString('en-US');
    const sum = () => { $('#total-now').textContent = rs(total.value); $('#each').textContent = rs(total.value / 4); total.setAttribute('aria-valuetext', rs(total.value)); };
    total.addEventListener('input', sum); sum();
  }

  /* ---------- the rally ---------- */
  const rally = $('.rally');
  if (!rally) return;
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  const canDraw = () => { try { const g = document.createElement('canvas').getContext('webgl2'); const ok = !!g; g?.getExtension('WEBGL_lose_context')?.loseContext(); return ok; } catch { return false; } };
  // Visitors who prefer less motion, save data or have no WebGL get the same story as three still pictures.
  if (calm.matches || navigator.connection?.saveData || !canDraw()) return;
  root.classList.add('live');
  if (location.hash) $(location.hash.replace(/[^#\w-]/g, ''))?.scrollIntoView();

  const intro = $('.intro'), cue = $('.cue'), shade = $('.shade'), wipe = $('.wipe'), canvas = $('#court'), stage = $('.stage');
  const beats = $$('.beats li'), marks = $$('.meter button');
  const spans = [[0.14, 0.33], [0.4, 0.61], [0.7, 0.89]]; // when each caption is on screen
  const clamp = (x) => Math.min(1, Math.max(0, x));
  let scene = null, now = -1, last = 0, frame = 0, wake = performance.now();

  const target = () => { const r = rally.getBoundingClientRect(); return clamp(-r.top / (r.height - innerHeight)); };
  const fade = (el, o, y) => { el.style.opacity = o; el.style.visibility = o > 0.02 ? 'visible' : 'hidden'; el.style.transform = `translateY(${y}px)`; };

  function paint(p, t) {
    fade(intro, 1 - clamp((p - 0.05) / 0.05), -clamp(p / 0.1) * 40);
    cue.style.opacity = 1 - clamp(p / 0.03);
    let on = -1;
    beats.forEach((b, i) => {
      const [a, z] = spans[i], x = clamp((p - a) / 0.03), y = clamp((z - p) / 0.025);
      fade(b, Math.min(x, y), (1 - x) * 24 - (1 - y) * 24);
      if (p >= a - 0.02) on = i;
    });
    marks.forEach((m, i) => (i === on ? m.setAttribute('aria-current', 'step') : m.removeAttribute('aria-current')));
    shade.style.opacity = 1 - clamp((p - 0.87) / 0.05);
    // the ball meets the lens and becomes the next section
    const w = clamp((p - 0.9) / 0.045);
    wipe.style.clipPath = `circle(${w * w * 75}vmax at 50% 50%)`;
    if (scene && w < 1) scene.set(p, Math.max(0, 1 - (t - wake) / 6000)); // the opening float settles after six seconds
  }
  function tick(t) {
    frame = 0;
    const to = target(), dt = Math.min(0.05, (t - last) / 1000 || 0.016); last = t;
    now = now < 0 ? to : now + (to - now) * (1 - Math.exp(-dt * 10));
    if (Math.abs(to - now) < 0.0002) now = to;
    paint(now, t);
    if (now !== to || (scene && now < 0.1 && t - wake < 6000)) ask();
  }
  const ask = () => { if (!frame && !document.hidden) frame = requestAnimationFrame(tick); };
  addEventListener('scroll', () => { if (rally.getBoundingClientRect().bottom > -innerHeight) ask(); }, { passive: true });
  document.addEventListener('visibilitychange', ask);
  marks.forEach((m) => m.addEventListener('click', () => {
    const top = rally.getBoundingClientRect().top + scrollY;
    scrollTo({ top: top + (rally.offsetHeight - innerHeight) * +m.dataset.at, behavior: 'smooth' });
  }));
  ask();

  const load = (src) => new Promise((ok, no) => { const s = document.createElement('script'); s.src = src; s.onload = ok; s.onerror = no; document.head.append(s); });
  const begin = async () => {
    try {
      await Promise.all([load('vendor/three.min.js'), load('js/scene.js'), document.fonts.load('40px "Archivo Black"')]);
      const s = window.PadelScene.create(canvas);
      let w = 0, h = 0;
      const fit = () => { // phone address bars change the height a little; ignore that
        if (stage.clientWidth === w && Math.abs(stage.clientHeight - h) < 120) return;
        w = stage.clientWidth; h = stage.clientHeight; s.resize(w, h); ask();
      };
      const watch = new ResizeObserver(fit); fit(); watch.observe(stage);
      canvas.addEventListener('webglcontextlost', () => { root.classList.remove('live', 'drawn'); scene = null; });
      scene = s; wake = performance.now(); now = target(); paint(now, wake); root.classList.add('drawn'); ask();
    } catch (e) { root.classList.remove('live'); console.warn('The rally could not start, showing pictures instead.', e); }
  };
  if (document.readyState === 'complete') begin(); else addEventListener('load', begin);
  calm.addEventListener('change', () => { if (calm.matches) location.reload(); });
})();

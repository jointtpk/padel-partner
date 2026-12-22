/* The padel rally on the home page, drawn with three.js.
 *
 * PadelScene.create(canvas) returns { set(p, idle), resize(w, h) }.
 * p runs from 0 to 1 and is the scroll position: the whole rally is a pure
 * function of p, so it plays forwards and backwards with the scrollbar.
 *
 *   0.00 - 0.12  opening pose
 *   0.12 - 0.36  serve: ball bounces, underarm hit at P.serve
 *   0.36 - 0.58  return: bounce, off the back glass, hit at P.ret
 *   0.58 - 0.92  lob, then the smash at P.smash, straight into the camera
 */
window.PadelScene = (() => {
  'use strict';
  const C = { navy: 0x06175c, deep: 0x0b2fbf, court: 0x1e46e0, sky: 0x3e6bff, ball: 0xdfff3a, ink: 0x0a1238, paper: 0xf6f4ee, hot: 0xff5a3c };
  const P = { serve: 0.28, ret: 0.54, smash: 0.80, end: 0.925 };
  const R = 0.14;      // ball radius (enlarged so it reads on screen)
  const ARM = 1.12;    // racket face centre to hand

  function create(canvas, opts = {}) {
    const T = window.THREE;
    const V = (x, y, z) => new T.Vector3(x, y, z);
    const renderer = new T.WebGLRenderer({ canvas, antialias: true, alpha: !!opts.alpha, preserveDrawingBuffer: !!opts.capture, powerPreference: 'high-performance' });
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = T.PCFSoftShadowMap;
    const scene = new T.Scene();
    const camera = new T.PerspectiveCamera(42, 1, 0.02, 120);

    /* ---------- small helpers ---------- */
    const tex = (w, h, draw, srgb = true) => {
      const c = document.createElement('canvas'); c.width = w; c.height = h;
      draw(c.getContext('2d'), w, h);
      const t = new T.CanvasTexture(c);
      if (srgb) t.colorSpace = T.SRGBColorSpace;
      t.anisotropy = 8;
      return t;
    };
    // Repeatable noise, so every visit and every still looks the same.
    let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
    const add = (geo, mat, x = 0, y = 0, z = 0, parent = scene) => {
      const m = new T.Mesh(geo, mat); m.position.set(x, y, z); parent.add(m); return m;
    };

    /* ---------- sky, light ---------- */
    const world = new T.Group(); scene.add(world);
    if (!opts.alpha) {
      scene.background = tex(4, 512, (g, w, h) => {
        const s = g.createLinearGradient(0, 0, 0, h);
        s.addColorStop(0, '#06175c'); s.addColorStop(0.42, '#0b2fbf'); s.addColorStop(0.62, '#3e6bff'); s.addColorStop(1, '#0b2fbf');
        g.fillStyle = s; g.fillRect(0, 0, w, h);
      });
      scene.fog = new T.Fog(0x2450e6, 16, 46);
    }
    const envScene = new T.Scene();
    envScene.background = new T.Color(0x16329c);
    const panel = (x, y, z, sx, sy, sz, k) => add(new T.BoxGeometry(sx, sy, sz), new T.MeshBasicMaterial({ color: new T.Color(k, k, k * 1.05) }), x, y, z, envScene);
    panel(0, 9, 0, 9, 0.2, 5, 7); panel(-9, 4, 4, 0.2, 4, 5, 4); panel(8, 5, -5, 0.2, 3, 6, 3); panel(0, -6, 0, 14, 0.2, 14, 0.35);
    const pm = new T.PMREMGenerator(renderer);
    scene.environment = pm.fromScene(envScene, 0.03).texture;
    pm.dispose();

    scene.add(new T.HemisphereLight(0xdfe7ff, 0x1e46e0, 0.7));
    const sun = new T.DirectionalLight(0xffffff, 2.1);
    sun.castShadow = true;
    sun.shadow.mapSize.set(1024, 1024);
    Object.assign(sun.shadow.camera, { left: -4, right: 4, top: 4, bottom: -4, near: 1, far: 24 });
    sun.shadow.bias = -0.0008; sun.shadow.normalBias = 0.02;
    scene.add(sun, sun.target);
    const fill = new T.DirectionalLight(0xe9edff, 1.0); // from the viewer, so faces never go grey
    scene.add(fill, fill.target);

    /* ---------- court ---------- */
    const turf = tex(1024, 512, (g, w, h) => {
      g.fillStyle = '#1e46e0'; g.fillRect(0, 0, w, h);
      for (let i = 0; i < 26000; i++) {
        g.fillStyle = rnd() > 0.5 ? 'rgba(255,255,255,.055)' : 'rgba(6,23,92,.11)';
        g.fillRect(rnd() * w, rnd() * h, 1.6, 1.6);
      }
      // sand gathered near the walls
      for (const [x, y, r] of [[0, 0, 200], [w, 0, 210], [0, h, 190], [w, h, 220], [w * .98, h * .5, 150], [w * .02, h * .5, 150]]) {
        const s = g.createRadialGradient(x, y, 0, x, y, r);
        s.addColorStop(0, 'rgba(185,200,255,.28)'); s.addColorStop(1, 'rgba(185,200,255,0)');
        g.fillStyle = s; g.fillRect(0, 0, w, h);
      }
    });
    const floor = add(new T.PlaneGeometry(20, 10), new T.MeshStandardMaterial({ map: turf, roughness: 0.95, envMapIntensity: 0.35 }), 0, 0, 0, world);
    floor.rotation.x = -Math.PI / 2; floor.receiveShadow = true;
    const out = add(new T.CircleGeometry(60, 40), new T.MeshStandardMaterial({ color: 0x0b2fbf, roughness: 1, envMapIntensity: 0.2 }), 0, -0.03, 0, world);
    out.rotation.x = -Math.PI / 2;
    const white = new T.MeshStandardMaterial({ color: 0xffffff, roughness: 0.8 });
    const line = (x, z, w, d) => { const l = add(new T.PlaneGeometry(w, d), white, x, 0.006, z, world); l.rotation.x = -Math.PI / 2; l.receiveShadow = true; };
    line(-6.95, 0, 0.07, 10); line(6.95, 0, 0.07, 10); line(0, 0, 14.2, 0.07);

    // net
    const netTex = tex(64, 64, (g) => { g.strokeStyle = '#0a1238'; g.lineWidth = 7; g.strokeRect(0, 0, 64, 64); });
    netTex.wrapS = netTex.wrapT = T.RepeatWrapping; netTex.repeat.set(110, 9);
    const net = add(new T.PlaneGeometry(10, 0.84), new T.MeshStandardMaterial({ map: netTex, transparent: true, alphaTest: 0.25, side: T.DoubleSide, roughness: 1 }), 0, 0.44, 0, world);
    net.rotation.y = Math.PI / 2;
    add(new T.BoxGeometry(0.03, 0.075, 10), white, 0, 0.88, 0, world);
    add(new T.BoxGeometry(0.032, 0.86, 0.07), white, 0, 0.43, 0, world);

    // steel frame, glass and fence
    const steel = new T.MeshStandardMaterial({ color: C.ink, roughness: 0.45, metalness: 0.4 });
    const glass = new T.MeshStandardMaterial({ color: 0xcfe0ff, transparent: true, opacity: 0.13, roughness: 0.05, metalness: 0, side: T.DoubleSide, depthWrite: false, envMapIntensity: 1.6 });
    const fenceTex = tex(64, 64, (g) => { g.strokeStyle = '#0a1238'; g.lineWidth = 5; g.strokeRect(0, 0, 64, 64); });
    fenceTex.wrapS = fenceTex.wrapT = T.RepeatWrapping;
    const fence = (w, h, x, y, z, ry) => {
      const t = fenceTex.clone(); t.repeat.set(w * 7, h * 7); t.needsUpdate = true;
      const m = add(new T.PlaneGeometry(w, h), new T.MeshBasicMaterial({ map: t, transparent: true, opacity: 0.55, side: T.DoubleSide, depthWrite: false }), x, y, z, world);
      m.rotation.y = ry;
    };
    const post = (x, z, h) => { const m = add(new T.BoxGeometry(0.09, h, 0.09), steel, x, h / 2, z, world); m.castShadow = false; };
    for (const s of [-1, 1]) {
      for (let i = 0; i <= 5; i++) post(s * 10, -5 + i * 2, 4);
      for (let i = 0; i < 5; i++) { const g = add(new T.PlaneGeometry(1.9, 2.96), glass, s * 10, 1.5, -4 + i * 2, world); g.rotation.y = Math.PI / 2; }
      fence(10, 1, s * 10, 3.5, 0, Math.PI / 2);
      add(new T.BoxGeometry(0.09, 0.09, 10), steel, s * 10, 3.0, 0, world);
      add(new T.BoxGeometry(0.09, 0.09, 10.1), steel, s * 10, 4.0, 0, world);
      for (const z of [-5, 5]) {
        add(new T.PlaneGeometry(1.92, 2.96), glass, s * 9, 1.5, z, world);
        add(new T.PlaneGeometry(1.92, 1.96), glass, s * 7, 1, z, world);
        post(s * 8, z, 4); post(s * 6, z, 3); post(s * 4, z, 3); post(s * 2, z, 3);
        fence(2, 1, s * 9, 3.5, z, 0); fence(2, 1, s * 7, 2.5, z, 0); fence(4, 3, s * 4, 1.5, z, 0);
        add(new T.BoxGeometry(2, 0.09, 0.09), steel, s * 9, 4, z, world);
        add(new T.BoxGeometry(6.1, 0.09, 0.09), steel, s * 5, 3, z, world);
      }
    }

    // floodlights
    const glowTex = tex(128, 128, (g) => {
      const s = g.createRadialGradient(64, 64, 0, 64, 64, 64);
      s.addColorStop(0, 'rgba(255,255,255,1)'); s.addColorStop(0.18, 'rgba(214,226,255,.55)'); s.addColorStop(1, 'rgba(120,150,255,0)');
      g.fillStyle = s; g.fillRect(0, 0, 128, 128);
    });
    const glow = (x, y, z, s, color, o) => {
      const m = new T.Sprite(new T.SpriteMaterial({ map: glowTex, color, opacity: o, transparent: true, depthWrite: false, blending: T.AdditiveBlending, fog: false }));
      m.position.set(x, y, z); m.scale.setScalar(s); world.add(m); return m;
    };
    const lamp = new T.MeshBasicMaterial({ color: 0xffffff, fog: false });
    for (const x of [-6, 6]) for (const z of [-5.5, 5.5]) {
      add(new T.CylinderGeometry(0.06, 0.09, 6.6, 8), steel, x, 3.3, z, world);
      add(new T.BoxGeometry(1.5, 0.12, 0.3), steel, x, 6.6, z, world);
      for (const k of [-0.45, 0, 0.45]) add(new T.BoxGeometry(0.36, 0.06, 0.24), lamp, x + k, 6.53, z, world);
      glow(x, 6.5, z, 4.6, 0xffffff, 0.75);
    }
    // soft lights of the club and city beyond the glass
    for (let i = 0; i < 70; i++) {
      const a = rnd() * Math.PI * 2, d = 24 + rnd() * 14;
      glow(Math.cos(a) * d, 0.6 + rnd() * rnd() * 7, Math.sin(a) * d, 0.5 + rnd() * 1.7, [0xb9c8ff, 0xffffff, C.ball, 0xffb020][(rnd() * 4) | 0], 0.25 + rnd() * 0.3);
    }

    /* ---------- racket ---------- */
    function racket(face, band, edge, letter) {
      const s = new T.Shape();
      s.moveTo(0, 0.64);
      s.bezierCurveTo(0.34, 0.64, 0.56, 0.42, 0.56, 0.1);
      s.bezierCurveTo(0.56, -0.24, 0.2, -0.44, 0.105, -0.8);
      s.lineTo(-0.105, -0.8);
      s.bezierCurveTo(-0.2, -0.44, -0.56, -0.24, -0.56, 0.1);
      s.bezierCurveTo(-0.56, 0.42, -0.34, 0.64, 0, 0.64);
      const heart = new T.Path();           // the open throat
      heart.moveTo(-0.13, -0.42); heart.quadraticCurveTo(0, -0.36, 0.13, -0.42);
      heart.quadraticCurveTo(0.075, -0.52, 0.035, -0.66); heart.quadraticCurveTo(0, -0.7, -0.035, -0.66);
      heart.quadraticCurveTo(-0.075, -0.52, -0.13, -0.42);
      s.holes.push(heart);
      for (let j = -4; j <= 5; j++) for (let i = -4; i <= 4; i++) {
        const x = i * 0.105 + (j & 1 ? 0.0525 : 0), y = 0.1 + j * 0.092;
        if ((x / 0.43) ** 2 + ((y - 0.12) / 0.43) ** 2 > 1) continue;
        const h = new T.Path(); h.absarc(x, y, 0.024, 0, Math.PI * 2, true); s.holes.push(h);
      }
      const geo = new T.ExtrudeGeometry(s, { depth: 0.11, bevelEnabled: true, bevelThickness: 0.025, bevelSize: 0.025, bevelSegments: 3, curveSegments: opts.fine ? 28 : 16 });
      geo.translate(0, 0, -0.055);
      const uv = geo.attributes.uv, nor = geo.attributes.normal, pos = geo.attributes.position;
      for (let i = 0; i < uv.count; i++) {  // same artwork, readable on both sides
        const f = nor.getZ(i) < 0 ? -1 : 1;
        uv.setXY(i, (f * pos.getX(i)) / 1.3 + 0.5, (pos.getY(i) + 0.85) / 1.55);
      }
      const art = tex(1024, 1220, (g, w, h) => {
        g.fillStyle = face; g.fillRect(0, 0, w, h);
        g.save(); g.translate(w / 2, h * 0.42); g.rotate(-0.5);
        g.fillStyle = band; g.fillRect(-w, 130, w * 2, 150);
        g.fillStyle = edge; g.fillRect(-w, 306, w * 2, 34);
        g.fillRect(-w, -330, w * 2, 22);
        g.restore();
        g.fillStyle = letter; g.textAlign = 'center'; g.textBaseline = 'middle';
        g.font = '900 330px "Archivo Black", Arial Black, sans-serif';
        g.fillText('PP', w / 2 - 14, h * 0.355);
        g.beginPath(); g.arc(w / 2 + 268, h * 0.355 + 98, 30, 0, 7); g.fillStyle = edge; g.fill();
      });
      const g = new T.Group();
      const body = add(geo, [
        new T.MeshStandardMaterial({ map: art, roughness: 0.34, metalness: 0.05 }),
        new T.MeshStandardMaterial({ color: edge, roughness: 0.4 }),
      ], 0, 0, 0, g);
      const wrap = tex(64, 256, (c, w, h) => {
        c.fillStyle = '#0a1238'; c.fillRect(0, 0, w, h); c.strokeStyle = '#33407f'; c.lineWidth = 5;
        for (let y = -40; y < h + 40; y += 32) { c.beginPath(); c.moveTo(0, y); c.lineTo(w, y + 32); c.stroke(); }
      });
      const grip = add(new T.CylinderGeometry(0.085, 0.085, 0.66, 24), new T.MeshStandardMaterial({ map: wrap, roughness: 0.85 }), 0, -1.12, 0, g);
      grip.scale.z = 0.88;
      const ring = add(new T.CylinderGeometry(0.1, 0.1, 0.05, 24), new T.MeshStandardMaterial({ color: edge, roughness: 0.4 }), 0, -0.8, 0, g); ring.scale.z = 0.9;
      const cap = add(new T.CylinderGeometry(0.095, 0.105, 0.07, 24), new T.MeshStandardMaterial({ color: edge, roughness: 0.4 }), 0, -1.47, 0, g); cap.scale.z = 0.9;
      g.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = m === body; } });
      scene.add(g);
      return g;
    }
    const A = racket('#f6f4ee', '#1e46e0', '#dfff3a', '#0a1238');
    const B = racket('#0a1238', '#ff5a3c', '#ff8a5c', '#f6f4ee');

    /* ---------- ball ---------- */
    const ball = new T.Group(); scene.add(ball);
    const felt = tex(256, 128, (g, w, h) => {
      g.fillStyle = '#808080'; g.fillRect(0, 0, w, h);
      for (let i = 0; i < 9000; i++) { g.fillStyle = rnd() > 0.5 ? '#a8a8a8' : '#5c5c5c'; g.fillRect(rnd() * w, rnd() * h, 1.3, 1.3); }
    }, false);
    const core = add(new T.SphereGeometry(R, 48, 32), new T.MeshStandardMaterial({ color: C.ball, emissive: 0x8fb000, emissiveIntensity: 0.5, roughness: 0.95, bumpMap: felt, bumpScale: 1.2, envMapIntensity: 0.6 }), 0, 0, 0, ball);
    core.castShadow = true;
    class Seam extends T.Curve {
      getPoint(t, o = V(0, 0, 0)) {
        const a = t * Math.PI * 2;
        return o.set(0.75 * Math.cos(a) + 0.25 * Math.cos(3 * a), 0.75 * Math.sin(a) - 0.25 * Math.sin(3 * a), 0.866 * Math.sin(2 * a)).multiplyScalar(R * 0.994);
      }
    }
    add(new T.TubeGeometry(new Seam(), 260, R * 0.055, 12, true), new T.MeshStandardMaterial({ color: 0xffffff, roughness: 0.9 }), 0, 0, 0, ball);

    /* ---------- where everything is at scroll position p ---------- */
    const lerp = (a, b, u) => a + (b - a) * u;
    const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
    const smooth = (u) => u * u * (3 - 2 * u);

    const cams = [ // p, position, look-at
      [0, V(-8.5, 1.55, 2.6), V(-5.5, 1.5, -0.2)],
      [0.1, V(-8.1, 1.45, 3.0), V(-5.4, 1.4, 0.0)],
      [0.21, V(-5.6, 1.1, 4.5), V(-6.0, 1.05, 0.2)],
      [0.29, V(-3.4, 1.15, 4.1), V(-4.6, 1.1, 0.3)],
      [0.37, V(-1.4, 2.1, 3.4), V(5.0, 0.9, -1.9)],
      [0.46, V(4.6, 1.35, 1.3), V(8.7, 1.0, -2.5)],
      [0.55, V(4.5, 1.25, 0.6), V(7.8, 1.35, -2.5)],
      [0.64, V(2.6, 1.3, 4.3), V(1.6, 3.5, -1.6)],
      [0.73, V(-0.3, 1.6, 2.0), V(-4.0, 3.0, 0.0)],
      [0.80, V(-0.75, 1.6, 1.35), V(-4.2, 2.75, 0.0)],
      [1.0, V(-0.75, 1.6, 1.35), V(-4.2, 2.75, 0.0)],
    ];
    const camEnd = cams[cams.length - 1][1];

    const hits = { serve: V(-5.05, 1.0, 0.7), ret: V(7.9, 1.15, -2.5), smash: V(-4.2, 3.1, 0) };
    const path = [ // from p, from point, extra arc height until the next row
      [0, V(-5.15, 1.95, 0.75), 0], [0.13, V(-5.15, 1.95, 0.75), 0.4525],
      [0.195, V(-5.15, R, 0.75), 0.215], [P.serve, hits.serve, 1.6],
      [0.42, V(5.4, R, -2.0), 0.4], [0.475, V(9.84, 1.25, -2.7), 0.2],
      [P.ret, hits.ret, 3.7], [P.smash, hits.smash, 0], [P.end, camEnd, 0], [1, camEnd, 0],
    ];
    function ballAt(p, o) {
      let i = 0; while (i < path.length - 2 && p >= path[i + 1][0]) i++;
      const [a, A0, h] = path[i], [b, B0] = path[i + 1], u = clamp((p - a) / (b - a));
      o.lerpVectors(A0, B0, u); o.y += 4 * h * u * (1 - u); return o;
    }

    // Racket poses: d points from face to hand, n is the way the face looks.
    const basis = new T.Matrix4();
    function pose(p, d, n, at) {
      const y = d.clone().normalize().negate(), z = n.clone().addScaledVector(y, -n.dot(y)).normalize();
      const q = new T.Quaternion().setFromRotationMatrix(basis.makeBasis(new T.Vector3().crossVectors(y, z), y, z));
      return { p, q, hand: at.clone().addScaledVector(y, -ARM) };
    }
    const contact = (p, d, n, hit) => pose(p, d, n, hit.clone().addScaledVector(n.clone().normalize(), -(R + 0.08)));
    const swing = (k, p, d, n, shift) => { const r = pose(p, d, n, V(0, 0, 0)); r.hand = k.hand.clone().add(shift); return r; };

    const sv = contact(P.serve, V(0, 0.25, -1), V(1, 0.22, 0), hits.serve);
    const sm = contact(P.smash, V(0.05, -1, 0.18), V(1, -0.3, 0.25), hits.smash);
    const keysA = [
      pose(0, V(-0.32, -1, 0.05), V(-0.86, 0.12, 0.62), V(-5.85, 1.72, 0.02)),
      pose(0.11, V(-0.3, -1, 0.05), V(-0.8, 0.12, 0.7), V(-5.9, 1.7, 0.0)),
      swing(sv, 0.215, V(0.9, 0.42, -0.42), V(0.4, 0.05, 0.92), V(-0.35, 0.1, 0)), sv,
      swing(sv, 0.335, V(-0.85, -0.45, -0.5), V(0.45, 0.35, -0.85), V(0.4, 0.45, 0)),
      swing(sm, 0.6, V(0.3, -1, 0.1), V(0.9, 0.2, 0.3), V(-0.5, -0.9, 0)),
      swing(sm, 0.735, V(0.86, -0.42, 0.25), V(0.42, 0.9, 0.1), V(-0.35, -0.12, 0)), sm,
      swing(sm, 0.86, V(-0.9, -0.42, 0.1), V(0.4, -0.9, 0.1), V(0.3, -0.3, 0)),
    ];
    const rt = contact(P.ret, V(0.05, 0.12, -1), V(-0.85, 0.5, 0.05), hits.ret);
    const keysB = [
      swing(rt, 0.3, V(-0.2, -1, -0.3), V(-1, 0, 0.3), V(0.2, -0.5, 0)),
      swing(rt, 0.48, V(-0.9, 0.12, -0.42), V(-0.4, 0.3, 0.9), V(0.15, -0.05, 0)), rt,
      swing(rt, 0.6, V(0.8, -0.55, -0.45), V(-0.45, 0.55, -0.85), V(-0.3, 0.4, 0)),
    ];
    function place(g, keys, p) {
      let i = 0; while (i < keys.length - 2 && p >= keys[i + 1].p) i++;
      const a = keys[i], b = keys[i + 1];
      let u = clamp((p - a.p) / (b.p - a.p));
      // speed up into the hit, slow down out of it
      const into = b === sv || b === rt || b === sm, from = a === sv || a === rt || a === sm;
      u = into ? u * u : from ? 1 - (1 - u) ** 2 : smooth(u);
      g.quaternion.slerpQuaternions(a.q, b.q, u);
      g.position.lerpVectors(a.hand, b.hand, u).add(V(0, ARM, 0).applyQuaternion(g.quaternion));
    }
    function track(p, col, o) { // smooth curve through the camera keys
      let i = 0; while (i < cams.length - 2 && p >= cams[i + 1][0]) i++;
      const k = (j) => cams[clamp(j, 0, cams.length - 1)], a = k(i), b = k(i + 1), z = k(i - 1), c = k(i + 2);
      const h = b[0] - a[0], u = clamp((p - a[0]) / h), u2 = u * u, u3 = u2 * u;
      for (const x of ['x', 'y', 'z']) {
        const m0 = i === 0 ? 0 : ((b[col][x] - z[col][x]) / (b[0] - z[0])) * h;
        const m1 = i + 2 >= cams.length - 1 ? 0 : ((c[col][x] - a[col][x]) / (c[0] - a[0])) * h;
        o[x] = (2 * u3 - 3 * u2 + 1) * a[col][x] + (u3 - 2 * u2 + u) * m0 + (3 * u2 - 2 * u3) * b[col][x] + (u3 - u2) * m1;
      }
      return o;
    }

    /* ---------- trail and impact ---------- */
    const N = 36, tp = new Float32Array(N * 6), tc = new Float32Array(N * 6), idx = [];
    for (let i = 0; i < N - 1; i++) { const a = i * 2; idx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
    const tg = new T.BufferGeometry();
    tg.setAttribute('position', new T.BufferAttribute(tp, 3)); tg.setAttribute('color', new T.BufferAttribute(tc, 3)); tg.setIndex(idx);
    const trail = add(tg, new T.MeshBasicMaterial({ vertexColors: true, transparent: true, blending: T.AdditiveBlending, depthWrite: false, side: T.DoubleSide, fog: false }));
    trail.frustumCulled = false;
    const q0 = V(0, 0, 0), q1 = V(0, 0, 0), tan = V(0, 0, 0), side = V(0, 0, 0), lime = new T.Color(C.ball);
    function drawTrail(p) {
      const span = 0.042, on = p > P.serve && p < P.end;
      trail.visible = on; if (!on) return;
      const start = Math.max(P.serve, p - span);
      for (let i = 0; i < N; i++) {
        const u = i / (N - 1), pp = lerp(start, p, u);
        ballAt(pp, q0); ballAt(Math.min(pp + 0.0015, P.end), q1);
        tan.subVectors(q1, q0);
        side.subVectors(camera.position, q0).cross(tan).normalize().multiplyScalar(R * 0.92 * Math.sqrt(u));
        q1.copy(q0).add(side).toArray(tp, i * 6); q0.sub(side).toArray(tp, i * 6 + 3);
        const k = u * u * 0.62;
        for (const o of [0, 3]) { tc[i * 6 + o] = lime.r * k; tc[i * 6 + o + 1] = lime.g * k; tc[i * 6 + o + 2] = lime.b * k; }
      }
      tg.attributes.position.needsUpdate = tg.attributes.color.needsUpdate = true;
    }
    const ringM = new T.MeshBasicMaterial({ color: 0xffffff, transparent: true, depthWrite: false, side: T.DoubleSide, fog: false });
    const ring = add(new T.RingGeometry(0.9, 1, 64), ringM);
    const flash = glow(0, 0, 0, 1, C.ball, 1);
    const shard = new T.InstancedMesh(new T.BoxGeometry(0.022, 0.022, 0.2), new T.MeshBasicMaterial({ color: C.ball, fog: false }), 18);
    shard.frustumCulled = false; scene.add(shard);
    const dirs = Array.from({ length: 18 }, (_, i) => { const a = (i / 18) * Math.PI * 2 + rnd() * 0.3; return [Math.cos(a), Math.sin(a), 0.2 + rnd() * 0.9, 0.7 + rnd() * 0.6]; });
    const dummy = new T.Object3D();
    const impacts = [[P.serve, hits.serve, V(1, 0.22, 0)], [P.ret, hits.ret, V(-0.85, 0.5, 0)], [P.smash, hits.smash, V(1, -0.3, 0.25)]];
    function drawImpact(p) {
      const hit = impacts.find(([h]) => p >= h && p < h + 0.05);
      ring.visible = flash.visible = shard.visible = !!hit; if (!hit) return;
      const u = (p - hit[0]) / 0.05, e = 1 - (1 - u) ** 3, n = hit[2];
      ring.position.copy(hit[1]); ring.lookAt(q0.copy(hit[1]).add(n)); ring.scale.setScalar(0.2 + e * 1.5); ringM.opacity = (1 - u) * 0.9;
      flash.position.copy(hit[1]); flash.scale.setScalar(1.2 + e * 2.4); flash.material.opacity = (1 - u) * 0.8;
      dirs.forEach(([x, y, z, s], i) => {
        dummy.position.set(x, y, z).multiplyScalar(0.25 + e * s * 1.5).applyQuaternion(ring.quaternion).add(hit[1]);
        dummy.lookAt(hit[1]); dummy.scale.setScalar(Math.max(0.001, 1 - u)); dummy.updateMatrix(); shard.setMatrixAt(i, dummy.matrix);
      });
      shard.instanceMatrix.needsUpdate = true;
    }

    /* ---------- drawing ---------- */
    let W = 1, H = 1;
    const look = V(0, 0, 0), bp = V(0, 0, 0);
    function resize(w, h, ratio) {
      W = w; H = h;
      renderer.setPixelRatio(ratio || Math.min(window.devicePixelRatio || 1, w < 800 ? 1.6 : 1.75));
      renderer.setSize(w, h, false);
      const a = w / h;
      camera.aspect = a;
      // hold a steady width of view on tall phone screens
      camera.fov = a >= 1.2 ? 42 : Math.min(74, (2 * Math.atan(Math.tan(0.4) / Math.max(a, 0.4)) * 180) / Math.PI);
      camera.updateProjectionMatrix();
    }
    function set(p, idle = 0) {
      p = clamp(p);
      track(p, 1, camera.position); track(p, 2, look); camera.lookAt(look);
      // leave room for the words: beside the action, or below it on phones
      const free = 1 - smooth(clamp((p - 0.8) / 0.1));
      const wide = W / H >= 1.2 && (W >= 900 || H <= 520);
      if (opts.center) camera.clearViewOffset();
      else camera.setViewOffset(W, H, wide ? -W * 0.19 * free : 0, wide ? 0 : H * (0.17 + 0.05 * clamp(1 - p / 0.15)) * free, W, H);
      ballAt(p, bp); ball.position.copy(bp); ball.visible = p < P.end;
      place(A, keysA, p); place(B, keysB, p); B.visible = p > 0.31;
      const f = clamp(1 - p / 0.1) * idle; // gentle float in the opening pose only
      if (f > 0) { A.position.y += Math.sin(idle * 9) * 0.035 * f; A.rotateY(Math.sin(idle * 7) * 0.09 * f); ball.position.y += Math.sin(idle * 9 + 1.4) * 0.05 * f; }
      ball.rotation.set(p * 46, p * 22, p * 31);
      sun.target.position.copy(p < 0.12 ? q0.copy(bp).lerp(A.position, 0.5) : bp).setY(1); sun.position.copy(sun.target.position).add(V(-2.6, 9.5, 4.2));
      fill.position.copy(camera.position); fill.target.position.copy(look);
      drawTrail(p); drawImpact(p);
      renderer.render(scene, camera);
    }
    return { set, resize, P, parts: { scene, world, A, B, ball, camera, renderer, sun } };
  }
  return { create, P };
})();

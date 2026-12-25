import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'camera.dart';

const _tau = math.pi * 2;

/// A padel ball, its seam turned by [turnX] and [turnY].
void paintBall(Canvas canvas, Offset at, double r,
    {double turnX = 0.5, double turnY = 0.4, bool glow = false, double opacity = 1}) {
  Color c(int v) => Color(v).withValues(alpha: opacity);
  if (glow) {
    canvas.drawCircle(at, r * 2.1, Paint()
      ..shader = ui.Gradient.radial(at, r * 2.1, [
        AppColors.ball.withValues(alpha: 0.42 * opacity),
        AppColors.ball.withValues(alpha: 0.42 * opacity),
        AppColors.ball.withValues(alpha: 0),
      ], [0, 0.38, 1]));
  }
  canvas.drawCircle(at, r, Paint()
    ..shader = ui.Gradient.radial(at - Offset(r * 0.32, r * 0.38), r * 1.45, [
      c(0xFFFBFFDF), c(0xFFE4F586), c(0xFFD4EE62), c(0xFF9DBC33), c(0xFF7E9A24),
    ], [0, 0.26, 0.58, 0.88, 1]));

  final seam = Path();
  var pen = false;
  final (cx, sx, cy, sy) = (math.cos(turnX), math.sin(turnX), math.cos(turnY), math.sin(turnY));
  for (var i = 0; i <= 60; i++) {
    final t = i / 60 * _tau;
    final a = 0.72 * math.cos(t) + 0.28 * math.cos(3 * t);
    final b = 0.72 * math.sin(t) - 0.28 * math.sin(3 * t);
    final d = 0.898 * math.sin(2 * t);
    final y1 = b * cx - d * sx, z1 = b * sx + d * cx;
    final x2 = a * cy + z1 * sy, z2 = -a * sy + z1 * cy;
    if (z2 > 0.02) {
      final p = at + Offset(x2, -y1) * (r * 0.985);
      pen ? seam.lineTo(p.dx, p.dy) : seam.moveTo(p.dx, p.dy);
      pen = true;
    } else {
      pen = false;
    }
  }
  canvas.drawPath(seam, Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = math.max(0.8, r * 0.1)
    ..color = Colors.white.withValues(alpha: 0.95 * opacity));
}

// ─── Racket ──────────────────────────────────────────────────────────────────

List<Offset> _curve(Offset a, Offset b, Offset c, Offset d, int n) => [
      for (var i = 0; i < n; i++)
        if ((i / n, 1 - i / n) case (final t, final u))
          a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t),
    ];

final _half = [
  ..._curve(const Offset(.15, -1.98), const Offset(.16, -1.6), const Offset(.15, -1.4), const Offset(.2, -1.24), 5),
  ..._curve(const Offset(.2, -1.24), const Offset(.34, -.92), const Offset(.98, -.72), const Offset(1, .08), 10),
  ..._curve(const Offset(1, .08), const Offset(1.02, .82), const Offset(.55, 1.2), const Offset(0, 1.2), 11),
];
final _outline = [..._half, const Offset(0, 1.2), for (final p in _half.reversed) Offset(-p.dx, p.dy)];
final _throat = [
  ..._curve(const Offset(0, -1.12), const Offset(.09, -.95), const Offset(.24, -.84), const Offset(.3, -.74), 5),
  ..._curve(const Offset(.3, -.74), const Offset(.18, -.62), const Offset(-.18, -.62), const Offset(-.3, -.74), 7),
  ..._curve(const Offset(-.3, -.74), const Offset(-.24, -.84), const Offset(-.09, -.95), const Offset(0, -1.12), 5),
];
final _holes = [
  for (var j = -2; j <= 3; j++)
    for (var i = -3; i <= 3; i++)
      if (Offset(i * .235 + (j.isOdd ? .1175 : 0), .18 + j * .215) case final h
          when Offset(h.dx / .74, (h.dy - .2) / .72).distance < 1)
        h,
];

/// The colours of a racket: its face from light to dark, its edge and holes.
enum RacketLook {
  navy(Color(0xFF5A6FB8), Color(0xFF22305F), Color(0xFF0F1630), AppColors.ball, Color(0xD906091A)),
  blue(AppColors.blue500, AppColors.blue800, AppColors.blue900, AppColors.ball, Color(0xD906091A)),
  tile(AppColors.blue500, AppColors.blue850, AppColors.blue900, AppColors.blue500, Color(0xD906091A)),
  white(Colors.white, Color(0xFFE3EAFF), Color(0xFFA9B9EC), AppColors.ball, Color(0xFF24346F));

  const RacketLook(this.light, this.body, this.dark, this.edge, this.hole);
  final Color light, body, dark, edge, hole;
}

/// A padel racket: a solid drilled face and a short grip. [s] is about half
/// the width of the face, and the turns are around the axes through its middle.
void paintRacket(Canvas canvas, Offset at, double s, double rx, double ry, double rz,
    {RacketLook look = RacketLook.navy}) {
  const thick = 0.13;
  final (cx, sx) = (math.cos(rx), math.sin(rx));
  final (cy, sy) = (math.cos(ry), math.sin(ry));
  final (cz, sz) = (math.cos(rz), math.sin(rz));
  Offset p(double a, double b, double c) {
    final x1 = a * cz - b * sz, y1 = a * sz + b * cz;
    final y2 = y1 * cx - c * sx, z2 = y1 * sx + c * cx;
    final k = s * 7 / (7 - (-x1 * sy + z2 * cy));
    return at + Offset((x1 * cy + z2 * sy) * k, -y2 * k);
  }

  final face = cx * cy >= 0 ? thick : -thick; // the side towards us
  final front = [for (final o in _outline) p(o.dx, o.dy, face)];
  final back = [for (final o in _outline) p(o.dx, o.dy, -face)];
  Path poly(Iterable<Offset> pts) => Path()..addPolygon(pts.toList(), true);
  final fill = Paint();

  canvas.drawPath(poly(back), fill..color = Color.lerp(look.edge, AppColors.ink, 0.55)!);
  final edge = Float32List(front.length * 12);
  final shades = Int32List(front.length * 6);
  for (var i = 0; i < front.length; i++) {
    final j = (i + 1) % front.length;
    final quad = [front[i], front[j], back[j], front[i], back[j], back[i]];
    final shade = ((front[j].dx - front[i].dx) / s * 2.2 + 0.25).clamp(0.0, 0.55);
    final color = Color.lerp(look.edge, AppColors.ink, shade)!.toARGB32();
    for (var k = 0; k < 6; k++) {
      edge[i * 12 + k * 2] = quad[k].dx;
      edge[i * 12 + k * 2 + 1] = quad[k].dy;
      shades[i * 6 + k] = color;
    }
  }
  canvas.drawVertices(ui.Vertices.raw(ui.VertexMode.triangles, edge, colors: shades),
      BlendMode.dst, fill);

  final facePath = poly(front);
  canvas.drawPath(facePath, Paint()
    ..shader = ui.Gradient.linear(p(-.8, 1.1, face), p(.7, -1.1, face),
        [look.light, look.body, look.dark], [0, .45, 1]));
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  canvas.drawPath(facePath, line..color = const Color(0x47FFFFFF)..strokeWidth = math.max(.6, s * .02));
  canvas.drawPath(
      Path()..addPolygon([
        for (final o in _outline)
          if (o.dy > -.72) p(o.dx * .87, .1 + (o.dy - .1) * .87, face),
      ], false),
      line..color = look.edge..strokeWidth = s * .035);

  final holes = poly(_throat.map((o) => p(o.dx, o.dy, face)));
  for (final h in _holes) {
    holes.addPolygon([
      for (var i = 0; i < 8; i++)
        p(h.dx + .058 * math.cos(i / 8 * _tau), h.dy + .058 * math.sin(i / 8 * _tau), face),
    ], true);
  }
  canvas.drawPath(holes, Paint()..color = look.hole);

  canvas.drawPath(
      poly([p(-.17, -1.98, face * 1.15), p(.17, -1.98, face * 1.15), p(.165, -1.32, face * 1.15), p(-.165, -1.32, face * 1.15)]),
      Paint()..color = AppColors.mist);
  final wrap = Path();
  for (var i = 0; i < 6; i++) {
    final a = p(-.17, -1.93 + i * .1, face * 1.16), b = p(.17, -1.84 + i * .1, face * 1.16);
    wrap..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy);
  }
  canvas.drawPath(wrap, line..color = const Color(0x5918213F)..strokeWidth = math.max(.6, s * .022));
}

// ─── Trophy ──────────────────────────────────────────────────────────────────

/// The outline of the cup from its foot up: how wide, and how high.
const _cup = [(.62, -1.15), (.62, -.93), (.42, -.88), (.36, -.78), (.13, -.6), (.11, -.36),
  (.2, -.22), (.5, -.02), (.7, .32), (.78, .72), (.8, 1.0)];

const _golds = [Color(0xFF683E08), Color(0xFFD68C22), AppColors.warn, Color(0xFFFFF3C8)];
Color _gold(double light) {
  final v = light.clamp(0.0, 0.999) * 3;
  return Color.lerp(_golds[v.floor()], _golds[v.floor() + 1], v - v.floor())!;
}

/// A golden cup about 2 [s] wide and high, turned by [spin].
void paintTrophy(Canvas canvas, Offset at, double s, double spin) {
  const tilt = 0.22;
  final (ct, st) = (math.cos(tilt), math.sin(tilt));
  Offset p(double r, double a, double h) =>
      at + Offset(r * math.sin(a), -(h * ct - r * math.cos(a) * st)) * s;
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void handle(double turn) {
    final path = Path()..addPolygon([
      for (var i = 0; i < 15; i++)
        if (-1.25 + i / 14 * 2.6 case final t)
          p(.72 + .46 * math.cos(t), spin + turn, .42 + .42 * math.sin(t)),
    ], false);
    canvas.drawPath(path, line..color = const Color(0xFF8C5A12)..strokeWidth = s * .17);
    canvas.drawPath(path, line..color = AppColors.warn..strokeWidth = s * .11);
    canvas.drawPath(path, line..color = const Color(0xD9FFF6D6)..strokeWidth = s * .03);
  }

  final turns = [math.pi / 2, -math.pi / 2];
  bool behind(double turn) => math.cos(spin + turn) < 0;
  turns.where(behind).forEach(handle);

  const n = 40;
  final rim = Path()..addPolygon([for (var i = 0; i < n; i++) p(.8, i / n * _tau, 1)], true);
  canvas.drawPath(rim, Paint()..color = const Color(0xFF7A4C0C));

  // Only the half towards us, a little past its edges.
  final spots = <double>[];
  final colors = <int>[];
  for (var j = 0; j < _cup.length - 1; j++) {
    final (r0, h0) = _cup[j];
    final (r1, h1) = _cup[j + 1];
    final up = (r0 - r1) / Offset(r1 - r0, h1 - h0).distance;
    int color(double a) {
      final light = .34 + .3 * math.cos(a + .75) + .2 * up +
          .5 * math.pow(math.max(0, math.cos(a + .62)), 14) +
          .18 * math.pow(math.max(0, math.cos(a - .95)), 10);
      return (j == 0
              ? Color.lerp(AppColors.ink, AppColors.blue500, light.clamp(0, 1) * .6)!
              : _gold(light))
          .toARGB32();
    }

    for (var i = 0; i < n; i++) {
      final a = -1.75 + 3.5 * i / n, b = -1.75 + 3.5 * (i + 1) / n;
      for (final (r, t, h) in [(r0, a, h0), (r0, b, h0), (r1, b, h1), (r0, a, h0), (r1, b, h1), (r1, a, h1)]) {
        final o = p(r, t, h);
        spots..add(o.dx)..add(o.dy);
        colors.add(color(t));
      }
    }
  }
  canvas.drawVertices(
      ui.Vertices.raw(ui.VertexMode.triangles, Float32List.fromList(spots), colors: Int32List.fromList(colors)),
      BlendMode.dst, Paint());
  canvas.drawPath(rim, line..color = const Color(0xFFFFF0C0)..strokeWidth = s * .035);
  turns.where((t) => !behind(t)).forEach(handle);
}

/// A soft shadow lying on the ground.
void paintGroundShadow(Canvas canvas, Offset at, double rx, double ry, double opacity) =>
    canvas.drawOval(Rect.fromCenter(center: at, width: rx * 2, height: ry * 2),
        Paint()..color = const Color(0xFF080E2C).withValues(alpha: opacity));

double turnBetween(double t, double from, double to) => mix(from, to, .5 + .5 * math.sin(t));

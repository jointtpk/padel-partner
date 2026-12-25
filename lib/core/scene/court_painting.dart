import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'camera.dart';

/// Where the four places of a line-up are on the court. The app always paired
/// places 0 and 2 against 1 and 3, so those two pairs each have a side.
const courtSpots = <(double x, double z)>[(-2.6, -5.4), (-2.6, 5.4), (2.6, -5.4), (2.6, 5.4)];

/// Paints a padel court to scale: 10 by 20 metres, with glass at the ends,
/// fences along the sides and a net. In layers, because players and the ball
/// go between them. A [small] one leaves out what would be too fine to see.
class CourtPainting {
  CourtPainting(this.camera, {this.small = false, this.lamps = false, this.onLight = false, this.litSide});

  final CourtCamera camera;
  final bool small;
  final bool lamps;

  /// On a light page the shadow is softer.
  final bool onLight;

  /// The side to light up, 0 for the far one.
  final int? litSide;

  Offset _p(double x, double y, double z) => camera.at(x, y, z);
  double get _m => camera.scale(0, 0, 0);
  double get _farSide => camera.side > 0 ? -5 : 5;

  Path _quad(double x0, double z0, double x1, double z1, [double y = 0]) => Path()
    ..addPolygon([_p(x0, y, z0), _p(x1, y, z0), _p(x1, y, z1), _p(x0, y, z1)], true);

  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  /// The raised floor, and the walls behind the players.
  void back(Canvas canvas) {
    canvas.drawPath(
        _quad(-5.6, -10.6, 5.6, 10.6, -1.2).shift(Offset(0, _m * 2.2)),
        Paint()
          ..color = onLight ? const Color(0x6118213F) : const Color(0xBF030718)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _m * 1.3));

    final deep = small ? 1.5 : 1.15;
    void edge(double x0, double z0, double x1, double z1, bool lit) {
      final a = _p(x0, 0, z0), b = _p(x1, 0, z1), c = _p(x1, -deep, z1), d = _p(x0, -deep, z0);
      final top = math.min(a.dy, b.dy), low = math.max(c.dy, d.dy);
      canvas.drawPath(Path()..addPolygon([a, b, c, d], true), Paint()
        ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, low + 1), lit
            ? const [Color(0xFF27407F), Color(0xFF131D42)]
            : const [Color(0xFF1C2F66), Color(0xFF0D1533)]));
      canvas.drawLine(_p(x0, -deep * .34, z0), _p(x1, -deep * .34, z1),
          _line(AppColors.ball, math.max(1, _m * .13)));
    }

    camera.side > 0 ? edge(6, 11, 6, -11, false) : edge(-6, -11, -6, 11, false);
    edge(-6, 11, 6, 11, true);
    final base = _quad(-6, -11, 6, 11);
    canvas.drawPath(base, _fill(const Color(0xFF23398A)));
    canvas.drawPath(base, _line(AppColors.blue200.withValues(alpha: .55), 1));

    final floor = _quad(-5, -10, 5, 10);
    canvas.drawPath(floor, Paint()
      ..shader = ui.Gradient.linear(_p(0, 0, -10), _p(0, 0, 10),
          const [Color(0xFF2F56C8), Color(0xFF4A78EA), Color(0xFF3A66DB)], const [0, .5, 1]));
    if (!small) {
      final bands = Path();
      for (var z = -10.0; z < 10; z += 4) {
        bands.addPath(_quad(-5, z, 5, z + 2), Offset.zero);
      }
      canvas.drawPath(bands, _fill(const Color(0x09FFFFFF)));
    }
    if (litSide != null) {
      canvas.drawPath(litSide == 0 ? _quad(-5, -10, 5, 0) : _quad(-5, 0, 5, 10),
          _fill(AppColors.ball.withValues(alpha: .62)));
    }
    final w = small ? .16 : .1;
    canvas.drawPath(
        _quad(-5, -6.95 - w, 5, -6.95)
          ..addPath(_quad(-5, 6.95, 5, 6.95 + w), Offset.zero)
          ..addPath(_quad(-w / 2, -6.95, w / 2, 6.95), Offset.zero),
        _fill(const Color(0xF2FFFFFF)));

    _side(canvas, _farSide, 1);
    _wall(canvas, -5, -10, 5, -10, 3, 1, 1);
    if (lamps) {
      // They would only be dots from above.
      final seen = 1 - ((camera.pitch - 1) / .5).clamp(0.0, 1.0);
      if (seen > 0) {
        for (final x in [-5.5, 5.5]) {
          _lamp(canvas, x, seen);
        }
      }
    }
  }

  void net(Canvas canvas) {
    const high = .92;
    canvas.drawPath(
        Path()..addPolygon([_p(-5, 0, 0), _p(5, 0, 0), _p(5, high, 0), _p(-5, high, 0)], true),
        _fill(const Color(0x6B0E1634)));
    if (!small) {
      final mesh = <Offset>[
        for (var i = 0; i <= 40; i++) ...[_p(-5 + i * .25, 0, 0), _p(-5 + i * .25, high, 0)],
        for (var h = .2; h < high; h += .2) ...[_p(-5, h, 0), _p(5, h, 0)],
      ];
      canvas.drawPoints(ui.PointMode.lines, mesh, _line(const Color(0x66E6EEFF), .5));
    }
    canvas.drawLine(_p(-5, high, 0), _p(5, high, 0), _line(Colors.white, math.max(1.4, _m * .16)));
    for (final x in [-5.0, 5.0]) {
      canvas.drawLine(_p(x, 0, 0), _p(x, 1.12, 0), _line(AppColors.ball, math.max(1.6, _m * .2)));
    }
  }

  /// The walls in front of the players, faint enough to see through.
  void front(Canvas canvas) {
    _side(canvas, -_farSide, .34);
    _wall(canvas, -5, 10, 5, 10, 3, 1, .34);
  }

  /// One long side: glass steps at the corners, a fence with a gap by the net.
  void _side(Canvas canvas, double x, double v) {
    for (final (z0, z1, glass, fence) in const [
      (-10.0, -8.0, 3.0, 1.0), (-8.0, -6.0, 2.0, 1.0), (-6.0, -1.0, 0.0, 3.0),
      (1.0, 6.0, 0.0, 3.0), (6.0, 8.0, 2.0, 1.0), (8.0, 10.0, 3.0, 1.0),
    ]) {
      _wall(canvas, x, z0, x, z1, glass, fence, v);
    }
  }

  void _wall(Canvas canvas, double x0, double z0, double x1, double z1, double glass, double fence, double v) {
    Offset p(double k, double h) => _p(mix(x0, x1, k), h, mix(z0, z1, k));
    Color c(int rgb, double a) => Color(rgb).withValues(alpha: a * v);
    final length = (x1 - x0).abs() + (z1 - z0).abs();
    if (glass > 0) {
      canvas.drawPath(Path()..addPolygon([p(0, 0), p(1, 0), p(1, glass), p(0, glass)], true), Paint()
        ..shader = ui.Gradient.linear(p(0, glass), p(1, 0) + const Offset(0, 1),
            [c(0xFFE2ECFF, .36), c(0xFFA0BAFF, .13), c(0xFFF0F6FF, .3), c(0xFF96B2FF, .12)],
            const [0, .45, .55, 1]));
      final n = math.max(1, (length / 2).round());
      canvas.drawPoints(ui.PointMode.lines,
          [for (var i = 0; i <= n; i++) ...[p(i / n, 0), p(i / n, glass)]],
          _line(c(0xFFE8F0FF, .6), small ? .6 : 1));
      canvas.drawLine(p(0, glass), p(1, glass), _line(c(0xFFFFFFFF, .85), small ? .9 : 1.4));
    }
    final high = glass + fence;
    if (!small) {
      final n = (length / .5).round();
      canvas.drawPoints(ui.PointMode.lines, [
        for (var i = 0; i <= n; i++) ...[p(i / n, glass), p(i / n, high)],
        for (var h = glass; h <= high + .01; h += .5) ...[p(0, h), p(1, h)],
      ], _line(c(0xFFBECEFA, .3), .6));
    }
    canvas.drawPoints(ui.PointMode.polygon, [p(0, 0), p(0, high), p(1, high), p(1, 0)],
        _line(c(0xFF7892DC, .9), small ? .8 : 1.6));
  }

  void _lamp(Canvas canvas, double x, double seen) {
    final foot = _p(x, 0, -10.4), head = _p(x, 6.4, -10.4), r = _m * 3.2;
    Color c(int rgb, double a) => Color(rgb).withValues(alpha: a * seen);
    canvas.drawLine(foot, head, _line(c(0xFF7F93CF, 1), math.max(1.2, _m * .13)));
    canvas.drawCircle(head, r, Paint()
      ..shader = ui.Gradient.radial(head, r,
          [c(0xFFFFFCE0, .85), c(0xFFEEF8BE, .28), c(0xFFEEF8BE, 0)], const [0, .25, 1]));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: head, width: _m * 1.7, height: _m * .44), const Radius.circular(2)),
        _fill(c(0xFFFFFDEB, 1)));
  }

  /// A flat circle on the floor.
  Path disc(double x, double z, double r) => Path()
    ..addPolygon([
      for (var i = 0; i < 28; i++)
        _p(x + math.cos(i / 28 * 2 * math.pi) * r, .01, z + math.sin(i / 28 * 2 * math.pi) * r),
    ], true);
}

/// How far a court's shadow and lights reach out of its box.
const _bleed = 40.0;

/// Draws [painting]s once and keeps them as a picture, so a court that stands
/// still costs next to nothing.
ui.Image courtImage(Size size, double ratio, void Function(Canvas) painting) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(ratio)
    ..translate(_bleed, _bleed);
  painting(canvas);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(
      ((size.width + _bleed * 2) * ratio).ceil(), ((size.height + _bleed * 2) * ratio).ceil());
  picture.dispose();
  return image;
}

void drawCourtImage(Canvas canvas, ui.Image image, Size size) => canvas.drawImageRect(
    image,
    Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
    (Offset.zero & size).inflate(_bleed),
    Paint()..filterQuality = FilterQuality.medium);

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'camera.dart';
import 'props.dart';

/// How a player stands: [y] metres above the court, how far into a stroke from
/// 0 to 1, how far into a cheer from 0 to 1, and [sway] from -1 to 1 while they
/// shift their weight.
typedef Pose = ({double y, double swing, double cheer, double sway});

const standing = (y: 0.0, swing: 0.0, cheer: 0.0, sway: 0.0);

P3 _mix3(P3 a, P3 b, double k) => (mix(a.$1, b.$1, k), mix(a.$2, b.$2, k), mix(a.$3, b.$3, k));

/// A padel player in three dimensions, built from round shapes and seen through
/// the same camera as the court. Everyone gets the same face under a cap: who
/// it is, the photo and name beside them say.
class Figure {
  /// Stands at ([x], [z]) on the court, facing the net, [height] metres tall.
  Figure(this.camera, {required this.x, required this.z, required this.height, this.pose = standing})
      : _facing = z < 0 ? 1.0 : -1.0;

  final CourtCamera camera;
  final double x, z, height;
  final Pose pose;
  final double _facing;

  static const _skin = Color(0xFFD9A273);
  static const _hair = Color(0xFF3A2A24);

  /// A point of the body, as parts of its height: to its own left, up, forward.
  P3 _world(P3 p) =>
      (x + p.$1 * _facing * height, pose.y + p.$2 * height, z + p.$3 * _facing * height);

  Offset at(P3 p) {
    final (x, y, z) = _world(p);
    return camera.at(x, y, z);
  }

  double _size(P3 p, double r) {
    final (x, y, z) = _world(p);
    return camera.scale(x, y, z) * r * height;
  }

  /// More is nearer to us.
  double _near(P3 p) {
    final (x, y, z) = _world(p);
    return camera.scale(x, y, z);
  }

  /// The outline around some balls of the body, as if a sheet were pulled tight
  /// over them.
  Path _around(List<(P3, double)> balls) => hullOf([
        for (final (p, r) in balls)
          if ((at(p), _size(p, r)) case (final o, final s))
            for (var i = 0; i < 18; i++)
              o + Offset(math.cos(i * math.pi / 9), math.sin(i * math.pi / 9)) * s,
      ]);

  // The body. The left of the player is +x.
  late final double _bob = pose.sway * .012;
  late final double _shift = pose.sway * .02;
  late final P3 _head = (_shift, .8 + _bob, .03);
  P3 _hip(double side) => (side * .07 + _shift, .38 + _bob, 0);
  P3 _knee(double side) => (side * .13 + _shift * .5, .21, .06);
  P3 _foot(double side) => (side * .15, .045, side < 0 ? -.04 : .02);
  P3 _shoulder(double side) => (side * .125 + _shift, .605 + _bob, .02);

  /// The hand with the racket, which is the right one.
  late final P3 _racketHand = _mix3(
      _mix3((-.29 + _shift, .55 + _bob, .15), (.06, .66, .34), pose.swing),
      (-.24, .95, .06), pose.cheer);
  late final P3 _freeHand = _mix3((.25 + _shift, .5 + _bob, .2), (.24, .95, .06), pose.cheer);

  List<(P3, double)> _shorts(double side) => [(_hip(side), .085), (_mix3(_hip(side), _knee(side), .62), .078)];
  List<(P3, double)> get _shirt => [for (final s in [1.0, -1.0]) ...[(_shoulder(s), .072), (_hip(s), .082)]];

  /// An arm bends a little down and out.
  P3 _elbow(double side, P3 hand) {
    final (x, y, z) = _mix3(_shoulder(side), hand, .5);
    return (x + side * .04, y - .05 * (1 - pose.cheer), z);
  }

  static Color _dark(Color c, [double k = .34]) => Color.lerp(c, const Color(0xFF101A44), k)!;
  static Color _light(Color c, [double k = .42]) => Color.lerp(c, Colors.white, k)!;

  /// Light comes from the upper left.
  void _round(Canvas canvas, Path shape, Color color) {
    final box = shape.getBounds();
    canvas.drawPath(shape, Paint()
      ..shader = ui.Gradient.linear(
          box.topLeft + Offset(box.width * .12, box.height * .05),
          box.bottomRight - Offset(box.width * .05, box.height * .2),
          [_light(color), color, _dark(color)], const [0, .45, 1]));
  }

  void paint(Canvas canvas, {required Color shirt, Color shorts = Colors.white, required Color cap}) {
    final parts = <(double, VoidCallback)>[];
    void part(P3 middle, VoidCallback draw) => parts.add((_near(middle), draw));
    void limb(P3 a, double ra, P3 b, double rb, Color color) =>
        part(_mix3(a, b, .5), () => _round(canvas, _around([(a, ra), (b, rb)]), color));

    for (final side in [1.0, -1.0]) {
      final knee = _knee(side), foot = _foot(side);
      limb(knee, .056, foot, .04, _skin);
      limb(_mix3(knee, foot, .55), .05, foot, .045, Colors.white); // sock
      limb((foot.$1, .035, foot.$3 - .03), .042, (foot.$1 + side * .012, .03, foot.$3 + .095), .037, AppColors.ball);
      part(_hip(side), () => _round(canvas, _around(_shorts(side)), shorts));
      final hand = side < 0 ? _racketHand : _freeHand;
      final shoulder = _shoulder(side), elbow = _elbow(side, hand);
      limb(elbow, .042, hand, .038, _skin);
      limb(shoulder, .062, _mix3(shoulder, elbow, .8), .058, shirt);
    }
    // In front of the shorts, which it hangs over.
    parts.add((_near((0, .55, .04)), () => _round(canvas, _around(_shirt), shirt)));

    final head = _head, r = _size(head, .155), middle = at(head);
    part((head.$1, head.$2 + .03, head.$3), () {
      canvas.drawCircle(middle, r, Paint()
        ..shader = ui.Gradient.radial(middle - Offset(r * .35, r * .3), r * 1.5,
            [_light(_skin, .3), _skin, _dark(_skin)], const [0, .5, 1]));
      _face(canvas, r);
    });
    P3 around(double turn, double up, double out) =>
        (head.$1 + math.sin(turn) * out, head.$2 + up, head.$3 + math.cos(turn) * out);
    part(around(math.pi, .06, .12), () => _round(canvas, hullOf([
          for (var i = -4; i <= 4; i++) ...[
            at(around(math.pi + i * .36, .05, .15)),
            at(around(math.pi + i * .3, -.055, .142)),
          ],
        ]), _hair));
    part((head.$1, head.$2 + .2, head.$3 + .03), () => _round(canvas, hullOf([
          for (var i = 0; i < 28; i++) ...[
            at(around(i * math.pi / 14, .035, .162)),
            at(around(i * math.pi / 14, .1, .135)),
            at(around(i * math.pi / 14, .137, .1)),
            at(around(i * math.pi / 14, .16, .05)),
          ],
        ]), cap));
    part((head.$1, head.$2 + .14, head.$3 + .24), () => _round(canvas, hullOf([
          for (var i = -3; i <= 3; i++) ...[
            at(around(i * .36, .05, .155)),
            at(around(i * .2, .055, .225)),
          ],
        ]), _dark(cap, .18)));
    part(_racketHand, () => _racket(canvas));

    parts.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, draw) in parts) {
      draw();
    }
  }

  void _face(Canvas canvas, double r) {
    // From behind there is nothing to see.
    if (_near((_head.$1, _head.$2, _head.$3 + .15)) <= _near(_head)) return;
    final ink = Paint()..color = _hair;
    for (final side in [-1.0, 1.0]) {
      canvas.drawCircle(at((_head.$1 + side * .056, _head.$2 - .03, _head.$3 + .145)), r * .115, ink);
    }
    canvas.drawPath(
        Path()..addPolygon([
          for (var i = -2; i <= 2; i++)
            at((_head.$1 + i * .02, _head.$2 - .088 + i * i * .0045, _head.$3 + .135)),
        ], false),
        ink
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * .1);
  }

  void _racket(Canvas canvas) {
    final hand = at(_racketHand), size = _size(_racketHand, .15);
    // The right hand is on our left when the player faces us.
    final out = at((-1, 0, 0)).dx < at((1, 0, 0)).dx ? 1.0 : -1.0;
    final lean = out * mix(mix(.62, -1.0, pose.swing), .35, pose.cheer);
    final tilt = -.1 - math.max(0, camera.pitch - .72) * 1.2;
    // Held at the grip, which is below the middle of the racket.
    final up = Offset(-math.sin(lean), -math.cos(lean) * math.cos(tilt)) * size * 1.62;
    paintRacket(canvas, hand + up, size, tilt, -.25 * out, lean, look: RacketLook.white);
    canvas.drawCircle(hand, _size(_racketHand, .043), Paint()..color = _skin);
  }

  /// Nobody yet: the shape of a player to be.
  void paintOpen(Canvas canvas, {required double opacity}) {
    final shape = Path()..addOval(Rect.fromCircle(center: at(_head), radius: _size(_head, .16)));
    void add(List<(P3, double)> balls) => shape.addPath(_around(balls), Offset.zero);
    for (final side in [1.0, -1.0]) {
      final hand = (side * .27, .42, .1), elbow = _elbow(side, hand);
      add([(_knee(side), .06), (_foot(side), .045)]);
      add(_shorts(side));
      add([(_shoulder(side), .062), (elbow, .05)]);
      add([(elbow, .046), (hand, .042)]);
    }
    add(_shirt);
    // As one layer, because the parts overlap.
    canvas.saveLayer(shape.getBounds().inflate(3), Paint()..color = Colors.white.withValues(alpha: opacity));
    canvas.drawPath(shape, Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3
      ..color = AppColors.ball);
    canvas.drawPath(shape, Paint()..color = const Color(0xFF2C4A8F));
    canvas.restore();
  }

  /// Where the player is on the screen, to tap them.
  Rect get area {
    final foot = at((0, 0, 0)), r = _size(_head, .3);
    return Rect.fromPoints(foot, at((0, 1, 0))).inflate(r);
  }
}

/// The smallest shape without dents around [points].
Path hullOf(List<Offset> all) {
  final points = [...all]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  List<Offset> half(Iterable<Offset> from) {
    final line = <Offset>[];
    for (final p in from) {
      while (line.length > 1) {
        final a = line[line.length - 2], b = line.last;
        if ((b.dx - a.dx) * (p.dy - a.dy) - (b.dy - a.dy) * (p.dx - a.dx) > 0) break;
        line.removeLast();
      }
      line.add(p);
    }
    return line..removeLast();
  }

  return Path()..addPolygon([...half(points), ...half(points.reversed)], true);
}

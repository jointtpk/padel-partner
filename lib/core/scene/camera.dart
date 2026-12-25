import 'dart:math' as math;
import 'dart:ui';

/// A point on the padel court in metres: [x] across, [y] up, [z] along, with
/// the middle of the net at 0. The side at -z is the far one.
typedef P3 = (double x, double y, double z);

double mix(double a, double b, double k) => a + (b - a) * k;

/// Looks down at the court from [pitch] above the ground, turned by [yaw], and
/// says where on the screen a point of the court is.
class CourtCamera {
  /// Fits the court with its walls into [box].
  CourtCamera({required this.yaw, required this.pitch, required Rect box})
      : _cy = math.cos(yaw), _sy = math.sin(yaw),
        _cp = math.cos(pitch), _sp = math.sin(pitch) {
    var a = double.infinity, b = double.infinity;
    var c = double.negativeInfinity, d = double.negativeInfinity;
    for (final p in _outline) {
      final o = at(p.$1, p.$2, p.$3);
      a = math.min(a, o.dx); c = math.max(c, o.dx);
      b = math.min(b, o.dy); d = math.max(d, o.dy);
    }
    final k = math.min(box.width / (c - a), box.height / (d - b));
    _f *= k;
    _origin = box.center - Offset((a + c) / 2, (b + d) / 2) * k;
  }

  final double yaw, pitch;
  final double _cy, _sy, _cp, _sp;
  double _f = 1000;
  Offset _origin = Offset.zero;

  static const _distance = 38.0;
  static const _outline = <P3>[
    (-6, -1.3, -11), (6, -1.3, -11), (-6, -1.3, 11), (6, -1.3, 11),
    (-6, 0, -11), (6, 0, -11), (-6, 0, 11), (6, 0, 11),
    (-5, 3.2, -10), (5, 3.2, -10), (-5, 3.2, 10), (5, 3.2, 10),
  ];

  double _depth(double x, double y, double z) =>
      _distance - ((-x * _sy + z * _cy) * _cp + y * _sp);

  /// Pixels per metre at a point.
  double scale(double x, double y, double z) => _f / _depth(x, y, z);

  Offset at(double x, double y, double z) {
    final s = scale(x, y, z);
    return _origin +
        Offset((x * _cy + z * _sy) * s, -(y * _cp - (-x * _sy + z * _cy) * _sp) * s);
  }

  /// Positive when the right-hand side of the court is the nearer one.
  double get side => -_sy;
}

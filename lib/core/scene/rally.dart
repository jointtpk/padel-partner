import 'dart:math' as math;

import 'camera.dart';
import 'court_painting.dart';

/// A ball going back and forth between the players, now and then off the glass
/// behind them, as padel is played.
class Rally {
  List<int> players = const [];
  P3? ball;

  /// The last places of the ball, oldest first.
  final trail = <P3>[];

  /// How long ago each player hit the ball, in seconds.
  final sinceHit = [9.0, 9.0, 9.0, 9.0];

  /// Where the ball last touched the glass, and how long ago.
  (double x, double z)? touched;
  double sinceTouch = 9;

  int? _from, _to;
  double _k = 0;
  int _shots = 0;
  bool _offGlass = false;

  static bool _far(int slot) => courtSpots[slot].$2 < 0;

  void _shoot(int from) {
    final others = players.where((p) => _far(p) != _far(from)).toList();
    _k = 0;
    _shots++;
    _from = from;
    _to = others.isEmpty ? null : others[_shots * 3 ~/ 2 % others.length];
    _offGlass = _shots % 3 == 0;
  }

  void step(double dt) {
    sinceTouch += dt;
    for (var i = 0; i < 4; i++) {
      sinceHit[i] += dt;
    }
    if (_to == null || !players.contains(_from) || !players.contains(_to)) {
      trail.clear();
      ball = null;
      if (players.isEmpty) return;
      _shoot(players.first);
      if (_to == null) return;
    }
    _k += dt / (_offGlass ? 1.75 : 1.25);
    final (ax, az) = courtSpots[_from!];
    final (bx, bz) = courtSpots[_to!];
    final side = bz.sign, k = math.min(1.0, _k), landX = mix(ax, bx, .8);
    double arc(double u, double from, double to, double high) => mix(from, to, u) + 4 * high * u * (1 - u);
    final P3 now;
    if (_offGlass) {
      final wallX = (bx * 1.25).clamp(-4.4, 4.4);
      if (k < .5) {
        final u = k / .5;
        now = (mix(ax, landX, u), arc(u, 1.5, .15, 3), mix(az, side * 6.6, u));
      } else if (k < .72) {
        final u = (k - .5) / .22;
        now = (mix(landX, wallX, u), arc(u, .15, 1.4, .5), mix(side * 6.6, side * 9.85, u));
      } else {
        if (_k - dt / 1.75 < .72) {
          touched = (wallX, side * 10);
          sinceTouch = 0;
        }
        final u = (k - .72) / .28;
        now = (mix(wallX, bx, u), arc(u, 1.4, 1.5, .4), mix(side * 9.85, bz, u));
      }
    } else if (k < .68) {
      final u = k / .68;
      now = (mix(ax, landX, u), arc(u, 1.5, .15, 2.7), mix(az, side * 3.4, u));
    } else {
      final u = (k - .68) / .32;
      now = (mix(landX, bx, u), arc(u, .15, 1.5, .7), mix(side * 3.4, bz, u));
    }
    ball = now;
    trail.add(now);
    if (trail.length > 9) trail.removeAt(0);
    if (_k >= 1) {
      sinceHit[_to!] = 0;
      _shoot(_to!);
    }
  }
}

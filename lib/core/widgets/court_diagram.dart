import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/player.dart';
import '../scene/camera.dart';
import '../scene/court_painting.dart';
import '../scene/moving.dart';
import '../scene/player_pin.dart';
import '../scene/props.dart';
import '../scene/rally.dart';
import '../theme/tokens.dart';

/// Where place [slot] is, as seen from the front of the court.
String placeOnCourt(int slot) =>
    const ['far left', 'near left', 'far right', 'near right'][slot];

/// The line-up on a raised padel court, with the players as markers. Drag
/// sideways to turn it.
class CourtDiagram extends StatelessWidget {
  const CourtDiagram({
    super.key,
    this.slotAssignments = const {},
    this.slotCount = 4,
    this.onClaimSlot,
    this.badges = const {},
    this.labels = const {},
    this.mine,
    this.fromTop = false,
    this.lamps = true,
    this.height,
    this.litSide,
    this.onSide,
  });

  /// slotIndex (0..3) -> Player who has claimed it. Places 0 and 2 are the far
  /// side of the net, 1 and 3 the near one.
  final Map<int, Player> slotAssignments;

  /// Number of places, typically `game.total`. Smaller games leave the rest of
  /// the court empty, so that nobody seems to be missing.
  final int slotCount;

  /// Tapped on a place, taken or open. When null, places are not interactive.
  final ValueChanged<int>? onClaimSlot;

  /// Slot index → what to show on the corner of the player there. Beside the
  /// middle of the marker, so that tapping the player still moves them.
  final Map<int, Widget> badges;

  /// Slot index → the name under the marker, if not the player's first name.
  final Map<int, String> labels;

  /// The place of the person holding the phone.
  final int? mine;

  /// Straight from above instead of at an angle.
  final bool fromTop;
  final bool lamps;
  final double? height;

  /// The side to light up, 0 for the far one.
  final int? litSide;

  /// Tapped on a side of the net or on someone there, 0 for the far one.
  final ValueChanged<int>? onSide;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, area) => CourtScene(
          size: Size(area.maxWidth, height ?? area.maxWidth * 1.02),
          players: slotAssignments,
          slotCount: slotCount.clamp(1, 4),
          onTap: onClaimSlot,
          badges: badges,
          labels: labels,
          mine: mine,
          fromTop: fromTop,
          lamps: lamps,
          litSide: litSide,
          onSide: onSide,
        ),
      );
}

/// A small court for a card. Only to look at: the card says the same in words.
class MiniCourt extends StatelessWidget {
  const MiniCourt({super.key, required this.players, this.slotCount = 4, this.mine, this.size = const Size(168, 122)});

  final Map<int, Player> players;
  final int slotCount;
  final int? mine;
  final Size size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: IgnorePointer(
          child: CourtScene(
            size: size,
            players: players,
            slotCount: slotCount.clamp(1, 4),
            mine: mine,
            small: true,
          ),
        ),
      );
}

class CourtScene extends StatefulWidget {
  const CourtScene({
    super.key,
    required this.size,
    required this.players,
    required this.slotCount,
    this.onTap,
    this.badges = const {},
    this.labels = const {},
    this.mine,
    this.fromTop = false,
    this.lamps = false,
    this.small = false,
    this.litSide,
    this.onSide,
  });

  final Size size;
  final Map<int, Player> players;
  final int slotCount;
  final ValueChanged<int>? onTap;
  final Map<int, Widget> badges;
  final Map<int, String> labels;
  final int? mine, litSide;
  final ValueChanged<int>? onSide;
  final bool fromTop, lamps, small;

  @override
  State<CourtScene> createState() => _CourtSceneState();
}

class _CourtSceneState extends State<CourtScene>
    with SingleTickerProviderStateMixin, SceneTime {
  late double _yaw = _goal.$1, _pitch = _goal.$2;
  double _turned = 0;

  final _rally = Rally();
  final _poses = List.generate(4, (_) => ValueNotifier<Pose>(standing));
  final _speeds = List.filled(4, 0.0);

  // The court as pictures, kept while the camera stands still.
  ui.Image? _back, _front;
  double _ratio = 1;
  late final _resumed = AppLifecycleListener(onResume: _forget); // the phone may drop them

  (double, double) get _goal => widget.small
      ? (-0.62, 0.66)
      : widget.fromTop
          ? (0.0, 1.5)
          : ((-0.5 + _turned).clamp(-1.35, 1.35), 0.72);

  bool get _turning => _goal != (_yaw, _pitch);

  @override
  void initState() {
    super.initState();
    _resumed;
    _rally.players = widget.players.keys.toList()..sort();
  }

  @override
  void didChangeDependencies() {
    final first = !moving;
    super.didChangeDependencies();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (ratio != _ratio) _forget();
    _ratio = ratio;
    if (first && moving && !widget.small) {
      for (var i = 0; i < 4; i++) {
        _drop(i, 5 + i * 2.4);
      }
    } else if (!moving) {
      for (final p in _poses) {
        p.value = standing;
      }
    }
  }

  @override
  void didUpdateWidget(CourtScene old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size || old.litSide != widget.litSide || old.lamps != widget.lamps) _forget();
    if (old.fromTop != widget.fromTop) _turned = 0;
    if (!moving) _settle();
    _rally.players = widget.players.keys.toList()..sort();
    if (moving) {
      for (final slot in widget.players.keys) {
        if (old.players[slot]?.id != widget.players[slot]?.id) _drop(slot, widget.small ? 5 : 9);
      }
      // The winners jump.
      if (widget.litSide != null && old.litSide != widget.litSide) {
        for (var i = 0; i < 4; i++) {
          if (i.isEven == (widget.litSide == 0)) _speeds[i] = 7.5;
        }
      }
    }
  }

  void _drop(int slot, double from) {
    if (slot > 3) return;
    _speeds[slot] = 0;
    _poses[slot].value = (y: from, lean: 0, swing: 0);
  }

  void _settle() {
    if (!_turning) return;
    _yaw = _goal.$1;
    _pitch = _goal.$2;
    _forget();
  }

  void _forget() {
    _back?.dispose();
    _front?.dispose();
    _back = _front = null;
  }

  @override
  void onTick(double dt) {
    if (_turning) {
      final (yaw, pitch) = _goal;
      final k = 1 - math.exp(-dt * 7);
      setState(() {
        _yaw = mix(_yaw, yaw, k);
        _pitch = mix(_pitch, pitch, k);
        if ((_yaw - yaw).abs() + (_pitch - pitch).abs() < 0.002) {
          _yaw = yaw;
          _pitch = pitch;
        }
        _forget();
      });
    }
    var landed = true;
    for (var i = 0; i < 4; i++) {
      var y = _poses[i].value.y;
      if (y > 0 || _speeds[i] != 0) {
        _speeds[i] -= 34 * dt;
        y += _speeds[i] * dt;
        if (y <= 0) {
          y = 0;
          _speeds[i] = _speeds[i] < -3 ? -_speeds[i] * 0.34 : 0;
        }
      }
      if (y > 0.4) landed = false;
      final hit = math.max(0.0, 1 - _rally.sinceHit[i] * 3.2);
      final swing = hit == 0 ? 0.0 : math.sin(hit * math.pi);
      _poses[i].value = (y: y, lean: swing * (i < 2 ? 0.16 : -0.16), swing: swing * 1.5);
    }
    if (landed) _rally.step(dt);
  }

  @override
  void dispose() {
    _resumed.dispose();
    _forget();
    for (final p in _poses) {
      p.dispose();
    }
    super.dispose();
  }

  // ─── Drawing ───────────────────────────────────────────────────────────────

  late CourtCamera _camera;

  CourtPainting get _painting => CourtPainting(_camera,
      small: widget.small, lamps: widget.lamps, onLight: widget.small, litSide: widget.litSide);

  double get _ballSize => widget.small ? 3 : 7.5;

  void _paintBottom(Canvas canvas, Size size) {
    if (_turning) {
      _painting.back(canvas);
    } else {
      drawCourtImage(canvas, _back ??= courtImage(size, _ratio, _painting.back), size);
    }
    for (var i = 0; i < widget.slotCount; i++) {
      final (x, z) = courtSpots[i];
      final high = 1 / (1 + _poses[i].value.y * .25);
      canvas.drawPath(_painting.disc(x + .25, z + .15, .9 * high + .1),
          Paint()..color = const Color(0xFF080E2C).withValues(alpha: .42 * high));
      if (widget.small) continue;
      final ring = Paint()..style = PaintingStyle.stroke;
      final marked = widget.players[i] == null || widget.mine == i;
      if (marked && moving) {
        final pulse = (time.value * .55 + i * .27) % 1;
        canvas.drawPath(_painting.disc(x, z, .7 + pulse * 1.1), ring
          ..strokeWidth = 1.8
          ..color = AppColors.ball.withValues(alpha: (1 - pulse) * .9));
      }
      canvas.drawPath(_painting.disc(x, z, .62), ring
        ..strokeWidth = 1.5
        ..color = marked ? AppColors.ball : const Color(0xB3FFFFFF));
    }
    if (_rally.ball case final b?) {
      canvas.drawPath(_painting.disc(b.$1, b.$3, .32 / (1 + b.$2 * .12)),
          Paint()..color = const Color(0x80080E2C));
    }
    _glassFlash(canvas, far: true);
    _ball(canvas, -100, courtSpots[0].$2);
  }

  void _paintMiddle(Canvas canvas, Size size) {
    _ball(canvas, courtSpots[0].$2, 0);
    _painting.net(canvas);
    _ball(canvas, 0, courtSpots[1].$2);
  }

  void _paintTop(Canvas canvas, Size size) {
    _ball(canvas, courtSpots[1].$2, 100);
    if (_turning) {
      _painting.front(canvas);
    } else {
      drawCourtImage(canvas, _front ??= courtImage(size, _ratio, _painting.front), size);
    }
    _glassFlash(canvas, far: false);
  }

  /// The ball, if it is now between [from] and [to] along the court.
  void _ball(Canvas canvas, double from, double to) {
    final ball = _rally.ball;
    if (ball == null || ball.$3 < from || ball.$3 >= to) return;
    final trail = _rally.trail;
    for (var i = 0; i < trail.length - 1; i++) {
      final (x, y, z) = trail[i];
      final k = (i + 1) / trail.length;
      canvas.drawCircle(_camera.at(x, y, z), _ballSize * k * .85,
          Paint()..color = const Color(0xFFDEF478).withValues(alpha: k * .32));
    }
    paintBall(canvas, _camera.at(ball.$1, ball.$2, ball.$3), _ballSize,
        turnX: time.value * 7, turnY: time.value * 4);
  }

  /// A ring on the glass where the ball bounced off it.
  void _glassFlash(Canvas canvas, {required bool far}) {
    final k = _rally.sinceTouch * 2.2;
    if (_rally.touched case (final x, final z) when k < 1 && (z < 0) == far) {
      final r = .3 + k * 1.7;
      canvas.drawPath(
          Path()..addPolygon([
            for (var i = 0; i < 24; i++)
              _camera.at((x + math.cos(i / 12 * math.pi) * r).clamp(-5.0, 5.0),
                  (1.4 + math.sin(i / 12 * math.pi) * r).clamp(0.0, 3.0), z),
          ], true),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = widget.small ? 1 : 2
            ..color = Colors.white.withValues(alpha: (1 - k) * .95));
    }
  }

  Widget _layer(void Function(Canvas, Size) paint) => Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: ScenePainter(paint, repaint: time),
            ),
          ),
        ),
      );

  // ─── Markers ───────────────────────────────────────────────────────────────

  double _radius(int slot) {
    final (x, z) = courtSpots[slot];
    final near = _camera.scale(x, 0, z) / _camera.scale(0, 0, 0);
    // Smaller on a small court, so that they don't cover it.
    final room = math.min(widget.size.width, widget.size.height * 1.05);
    final full = widget.small ? 12.0 : (room / 16.5).clamp(16.0, 24.0);
    return full * mix(near, 1, .45);
  }

  /// Puts [child] at [left] and [top] from the tip of the marker in [slot], and
  /// moves it along with the marker.
  Widget _onPin(int slot, Object key, double left, double top, Widget child) {
    final (x, z) = courtSpots[slot];
    final tip = _camera.at(x, 0, z);
    return Positioned(
      key: ValueKey((key, slot)),
      left: tip.dx + left,
      top: tip.dy + top,
      child: ValueListenableBuilder(
        valueListenable: _poses[slot],
        child: child,
        builder: (context, pose, child) => Transform.translate(
          offset: _camera.at(x, pose.y, z) - tip,
          child: Transform.rotate(
            angle: pose.lean,
            alignment: Alignment.topLeft,
            origin: Offset(-left, -top),
            child: child,
          ),
        ),
      ),
    );
  }

  void _tapped(Offset at) {
    final a = _camera.at(-5, 0, 0), b = _camera.at(5, 0, 0);
    final net = mix(a.dy, b.dy, (at.dx - a.dx) / (b.dx - a.dx));
    widget.onSide!(at.dy < net ? 0 : 1);
  }

  Widget _pin(int slot) {
    final onTap = widget.onTap ?? (widget.onSide == null ? null : (slot) => widget.onSide!(slot % 2));
    final r = _radius(slot);
    final size = PlayerPin.sizeOf(r);
    final player = widget.players[slot];
    final pin = PlayerPin(
      radius: r,
      player: player,
      mine: widget.mine == slot,
      inviting: widget.onTap != null,
      small: widget.small,
      pose: _poses[slot],
    );
    return _onPin(
      slot, 'pin', -r, -size.height,
      Semantics(
        container: true,
        button: onTap != null,
        label: '${player?.name ?? 'Open place'}, ${placeOnCourt(slot)}',
        excludeSemantics: true,
        onTap: onTap == null ? null : () => onTap(slot),
        child: onTap == null
            ? pin
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(slot),
                child: pin,
              ),
      ),
    );
  }

  Widget _name(int slot) {
    final (x, z) = courtSpots[slot];
    final tip = _camera.at(x, 0, z);
    final player = widget.players[slot];
    final mine = widget.mine == slot;
    const width = 96.0;
    return Positioned(
      left: tip.dx - width / 2,
      top: tip.dy + 7,
      width: width,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: mine ? AppColors.ball : AppColors.ink.withValues(alpha: .92),
                borderRadius: BorderRadius.circular(kBorderRadiusPill),
              ),
              child: Text(
                widget.labels[slot] ?? player?.name.split(' ').first ?? 'Open',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                style: AppFonts.body(9,
                    weight: FontWeight.w700,
                    color: mine
                        ? AppColors.ink
                        : player == null ? AppColors.ball : Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size, small = widget.small;
    _camera = CourtCamera(
      yaw: _yaw,
      pitch: _pitch,
      box: small
          ? Rect.fromLTRB(4, size.height * .2, size.width - 4, size.height - 10)
          : Rect.fromLTRB(16, size.height * (widget.lamps ? .23 : .14), size.width - 16, size.height * .95),
    );
    // Back to front: which of two neighbours is nearer depends on the turn.
    List<int> side(List<int> slots) => [
          for (final i in _camera.side >= 0 ? slots : slots.reversed)
            if (i < widget.slotCount) i,
        ];
    final far = side([0, 2]), near = side([1, 3]);
    final scene = SizedBox.fromSize(
      size: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _layer(_paintBottom),
          for (final i in far) _pin(i),
          _layer(_paintMiddle),
          for (final i in near) _pin(i),
          _layer(_paintTop),
          if (!small) ...[
            for (var i = 0; i < widget.slotCount; i++) _name(i),
            for (final MapEntry(key: i, value: badge) in widget.badges.entries)
              if (i < widget.slotCount)
                _onPin(i, 'badge', _radius(i) * .74 - 14, _radius(i) * -1.28 - 14,
                    SizedBox.square(dimension: 38, child: badge)),
          ],
        ],
      ),
    );
    if (small) return scene;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: widget.onSide == null ? null : (tap) => _tapped(tap.localPosition),
      onHorizontalDragUpdate: widget.fromTop
          ? null
          : (drag) => setState(() {
                _turned = (_turned + drag.delta.dx * .009).clamp(-.85, 1.85);
                if (!moving) _settle();
              }),
      child: scene,
    );
  }
}

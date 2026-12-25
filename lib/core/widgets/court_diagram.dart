import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/player.dart';
import '../scene/camera.dart';
import '../scene/court_painting.dart';
import '../scene/moving.dart';
import '../scene/figure.dart';
import '../scene/props.dart';
import '../scene/rally.dart';
import '../theme/tokens.dart';
import 'avatar_widget.dart';

/// Where place [slot] is, as seen from the front of the court.
String placeOnCourt(int slot) =>
    const ['far left', 'near left', 'far right', 'near right'][slot];

/// The line-up on a raised padel court, with a figure for each player and their
/// photo and name at their feet. Drag sideways to turn it.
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

  /// Slot index → what to show beside the legs of the player there. Next to the
  /// player, so that tapping them still moves them.
  final Map<int, Widget> badges;

  /// Slot index → the name to show, if not the player's first name.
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
  final _poses = List<Pose>.filled(4, standing);
  final _speeds = List.filled(4, 0.0);
  double _sinceWin = 0;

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
      _poses.fillRange(0, 4, standing);
    }
  }

  @override
  void didUpdateWidget(CourtScene old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size || old.litSide != widget.litSide || old.lamps != widget.lamps) _forget();
    if (old.fromTop != widget.fromTop) _turned = 0;
    if (old.litSide != widget.litSide) _sinceWin = 0;
    if (!moving) _settle();
    _rally.players = widget.players.keys.toList()..sort();
    if (moving) {
      for (final slot in widget.players.keys) {
        if (old.players[slot]?.id != widget.players[slot]?.id) _drop(slot, widget.small ? 5 : 9);
      }
    }
  }

  void _drop(int slot, double from) {
    if (slot > 3) return;
    _speeds[slot] = 0;
    _poses[slot] = (y: from, swing: 0, cheer: 0, sway: 0);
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
    _sinceWin += dt;
    for (var i = 0; i < 4; i++) {
      final won = widget.litSide != null && i % 2 == widget.litSide;
      var y = _poses[i].y;
      if (won && y == 0 && _speeds[i] == 0) _speeds[i] = 8; // the winners jump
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
      _poses[i] = (
        y: y,
        swing: hit == 0 ? 0 : math.sin(hit * math.pi),
        cheer: won ? math.min(1, _sinceWin * 5) : 0,
        sway: math.sin(time.value * 3 + i * 1.7),
      );
    }
    if (landed) _rally.step(dt);
  }

  @override
  void dispose() {
    _resumed.dispose();
    _forget();
    super.dispose();
  }

  // ─── Drawing ───────────────────────────────────────────────────────────────

  late CourtCamera _camera;

  CourtPainting get _painting => CourtPainting(_camera,
      small: widget.small, lamps: widget.lamps, onLight: widget.small, litSide: widget.litSide);

  double get _ballSize => widget.small ? 3 : 7.5;

  void _paint(Canvas canvas, Size size) {
    if (_turning) {
      _painting.back(canvas);
    } else {
      drawCourtImage(canvas, _back ??= courtImage(size, _ratio, _painting.back), size);
    }
    for (var i = 0; i < widget.slotCount; i++) {
      final (x, z) = courtSpots[i];
      final high = 1 / (1 + _poses[i].y * .25);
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

    // Back to front.
    const back = -5.4, front = 5.4;
    _ball(canvas, -100, back);
    for (final i in _side(0)) {
      _paintPlayer(canvas, i);
    }
    _ball(canvas, back, 0);
    _painting.net(canvas);
    _ball(canvas, 0, front);
    for (final i in _side(1)) {
      _paintPlayer(canvas, i);
    }
    _ball(canvas, front, 100);
    if (_turning) {
      _painting.front(canvas);
    } else {
      drawCourtImage(canvas, _front ??= courtImage(size, _ratio, _painting.front), size);
    }
    _glassFlash(canvas, far: false);
  }

  void _paintPlayer(Canvas canvas, int slot) {
    final player = widget.players[slot];
    if (player == null) {
      _figure(slot).paintOpen(canvas, opacity: widget.small ? .6 : .72);
      return;
    }
    final mine = widget.mine == slot;
    _figure(slot, _poses[slot]).paint(canvas,
        shirt: mine ? AppColors.ball : player.avatarColor,
        shorts: mine ? AppColors.ink : Colors.white,
        cap: mine ? AppColors.ink : AppColors.blue50);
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

  // ─── Players ───────────────────────────────────────────────────────────────

  /// The places on one side, the farther one first. Which that is depends on how
  /// the court is turned.
  List<int> _side(int side) => [
        for (final i in _camera.side >= 0 ? [side, side + 2] : [side + 2, side])
          if (i < widget.slotCount) i,
      ];

  Figure _figure(int slot, [Pose pose = standing]) {
    final (x, z) = courtSpots[slot];
    final near = _camera.scale(x, 0, z), middle = _camera.scale(0, 0, 0);
    // Much taller than people are, or nobody would see who is who. The far ones
    // a little more, and all of them less on a small court.
    final room = math.min(widget.size.width, widget.size.height * 1.05);
    final tall = widget.small ? math.min(40.0, widget.size.width * .25) : (room / 4.5).clamp(58.0, 88.0);
    return Figure(_camera,
        x: x, z: z, height: tall * mix(near / middle, 1, .45) / near, pose: pose);
  }

  void _tapped(Offset at) {
    final a = _camera.at(-5, 0, 0), b = _camera.at(5, 0, 0);
    final net = mix(a.dy, b.dy, (at.dx - a.dx) / (b.dx - a.dx));
    widget.onSide!(at.dy < net ? 0 : 1);
  }

  void Function(int slot)? get _onTap =>
      widget.onTap ?? (widget.onSide == null ? null : (slot) => widget.onSide!(slot % 2));

  /// Where to tap for the player or the open place in [slot].
  Widget _place(int slot) {
    final onTap = _onTap;
    final player = widget.players[slot];
    final plus = player == null
        ? Align(
            alignment: const Alignment(0, .12),
            child: EmptySlotWidget(size: 32, tappable: widget.onTap != null, outlined: false),
          )
        : null;
    return Positioned.fromRect(
      key: ValueKey(('place', slot)),
      rect: _figure(slot).area,
      child: Semantics(
        container: true,
        button: onTap != null,
        label: '${player?.name ?? 'Open place'}, ${placeOnCourt(slot)}',
        excludeSemantics: true,
        onTap: onTap == null ? null : () => onTap(slot),
        child: onTap == null
            ? plus
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(slot),
                child: plus,
              ),
      ),
    );
  }

  /// Where the feet of the player in [slot] are, and on which side of their
  /// partner that is: -1 for left and 1 for right.
  ({Offset foot, Offset partner, double side}) _stand(int slot) {
    final (x, z) = courtSpots[slot];
    final foot = _camera.at(x, 0, z), partner = _camera.at(-x, 0, z);
    return (foot: foot, partner: partner, side: foot.dx < partner.dx ? -1 : 1);
  }

  /// The photo and name at someone's feet.
  Widget _name(int slot) {
    final (:foot, :partner, :side) = _stand(slot);
    final player = widget.players[slot];
    final mine = widget.mine == slot;
    const width = 112.0;
    // Two that would touch start from the middle between them instead.
    final apart = foot - partner;
    final close = apart.dy.abs() < 34 && apart.dx.abs() < width;
    final middle = (foot.dx + partner.dx) / 2;
    return Positioned(
      left: !close
          ? foot.dx - width / 2
          : side < 0 ? middle - width - 1 : middle + 1,
      // Seen from above, the feet are under the body.
      top: foot.dy + 5 + math.max(0, _pitch - .8) * 16,
      width: width,
      child: ExcludeSemantics(
        child: Align(
          alignment: close ? Alignment(-side, 0) : Alignment.center,
          child: GestureDetector(
            onTap: _onTap == null ? null : () => _onTap!(slot),
            child: Container(
              padding: EdgeInsets.fromLTRB(player == null ? 9 : 2, 2, 9, 2),
              decoration: BoxDecoration(
                color: mine ? AppColors.ball : AppColors.ink.withValues(alpha: .92),
                borderRadius: BorderRadius.circular(kBorderRadiusPill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (player != null) ...[
                    AvatarWidget(player: player, size: 26),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [badge] beside the legs of the player in [slot], away from their partner.
  Widget _badge(int slot, Widget badge) {
    final (:foot, partner: _, :side) = _stand(slot);
    return Positioned(
      left: foot.dx + side * _figure(slot).area.width * .44 - 19,
      top: foot.dy - 32,
      width: 38,
      height: 38,
      child: badge,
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
    final scene = SizedBox.fromSize(
      size: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: ScenePainter(_paint, repaint: time)),
              ),
            ),
          ),
          if (!small) ...[
            for (final i in [..._side(0), ..._side(1)]) _place(i),
            for (var i = 0; i < widget.slotCount; i++) _name(i),
            for (final MapEntry(key: i, value: badge) in widget.badges.entries)
              if (i < widget.slotCount) _badge(i, badge),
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

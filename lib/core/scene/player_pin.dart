import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/player.dart';
import '../theme/tokens.dart';
import '../widgets/avatar_widget.dart';
import 'moving.dart';
import 'props.dart';

/// How a marker stands: [y] metres above the court, leaning, and how far the
/// racket has swung.
typedef Pose = ({double y, double lean, double swing});

const standing = (y: 0.0, lean: 0.0, swing: 0.0);

/// A player as a marker on a map, whose tip stands on the court at the middle
/// of the bottom. An open place is a dashed outline.
class PlayerPin extends StatelessWidget {
  const PlayerPin({
    super.key,
    required this.radius,
    required this.player,
    this.mine = false,
    this.inviting = false,
    this.small = false,
    this.pose,
  });

  /// Of the round head.
  final double radius;
  final Player? player;

  /// Whether this is the person holding the phone.
  final bool mine;

  /// Whether an open place shows a plus, which invites a tap.
  final bool inviting;

  /// On a small court the player holds no racket.
  final bool small;
  final ValueNotifier<Pose>? pose;

  static Size sizeOf(double radius) => Size(radius * 2, radius * 3.02);

  @override
  Widget build(BuildContext context) {
    final r = radius;
    final face = r * 0.84;
    return SizedBox.fromSize(
      size: sizeOf(r),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (player != null && !small)
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: ScenePainter(
                    (canvas, size) => paintRacket(canvas, Offset(0, r * 0.58), r * 0.86,
                        -0.1, -0.25, 0.6 - (pose?.value.swing ?? 0), look: RacketLook.white),
                    repaint: pose,
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PinPainter(open: player == null, mine: mine, small: small),
              ),
            ),
          ),
          Positioned(
            left: r - face,
            top: r - face,
            child: player == null
                ? EmptySlotWidget(size: face * 2, tappable: inviting, outlined: false)
                : AvatarWidget(player: player!, size: face * 2),
          ),
        ],
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  const _PinPainter({required this.open, required this.mine, required this.small});
  final bool open, mine, small;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2, tip = size.height;
    final drop = Path()
      ..moveTo(r, tip)
      ..cubicTo(r * .78, tip - r * .55, 0, r * 1.85, 0, r)
      ..arcTo(Rect.fromCircle(center: Offset(r, r), radius: r), math.pi, math.pi, false)
      ..cubicTo(r * 2, r * 1.85, r * 1.22, tip - r * .55, r, tip)
      ..close();
    if (open) {
      canvas.drawPath(drop, Paint()
        ..color = small ? const Color(0x61EEF8BE) : AppColors.blue900.withValues(alpha: .5));
      final dashes = Path();
      for (final line in drop.computeMetrics()) {
        final n = (line.length / (r * .46)).round();
        for (var i = 0; i < n; i++) {
          final from = i * line.length / n;
          dashes.addPath(line.extractPath(from, from + line.length / n * .57), Offset.zero);
        }
      }
      canvas.drawPath(dashes, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .1
        ..color = AppColors.ball);
      return;
    }
    final side = Paint()..color = mine ? const Color(0xFF86A122) : const Color(0xFF8D9CCB);
    for (var d = math.max(2.0, r * .16); d > 0; d -= .8) {
      canvas.drawPath(drop.shift(Offset(d, 0)), side);
    }
    canvas.drawPath(drop, Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, tip), mine
          ? const [Color(0xFFF2FBBE), AppColors.ball, AppColors.ballDeep]
          : const [Colors.white, AppColors.blue50, Color(0xFFB9C6EE)], const [0, .6, 1]));
  }

  @override
  bool shouldRepaint(_PinPainter old) =>
      old.open != open || old.mine != mine || old.small != small;
}

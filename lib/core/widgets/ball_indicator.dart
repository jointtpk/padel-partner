import 'package:flutter/material.dart';

import '../scene/props.dart';
import '../theme/tokens.dart';

/// A ball on a short line, under the open tab.
class BallIndicator extends Decoration {
  const BallIndicator();

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _BallIndicatorPainter();
}

class _BallIndicatorPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final tab = offset & configuration.size!;
    final at = Offset(tab.center.dx, tab.bottom - 5);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: at, width: tab.width, height: 3), const Radius.circular(2)),
        Paint()..color = AppColors.ball);
    // Rolls as it moves to another tab.
    paintBall(canvas, at, 6.5, turnY: at.dx / 6.5);
  }
}

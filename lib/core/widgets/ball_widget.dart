import 'package:flutter/material.dart';

import '../scene/moving.dart';
import '../scene/props.dart';

/// A padel ball that stands still.
class BallWidget extends StatelessWidget {
  const BallWidget({super.key, this.size = 44, this.glow = true});

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: ScenePainter((canvas, area) =>
              paintBall(canvas, area.center(Offset.zero), size / 2, glow: glow)),
        ),
      );
}

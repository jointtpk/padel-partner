import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'camera.dart';
import 'moving.dart';
import 'props.dart';

/// 0 on the ground, 1 at the top: where a ball is that bounces every [every]
/// seconds.
double _bounce(double t, double every) {
  final u = t / every % 1;
  return 4 * u * (1 - u);
}

/// A racket keeping a ball in the air, for the top of the home page.
class RacketAndBall extends StatelessWidget {
  const RacketAndBall({super.key, this.size = const Size(170, 160)});
  final Size size;

  @override
  Widget build(BuildContext context) => MovingPicture(
        size: size,
        paint: (canvas, size, t) {
          const every = 1.05;
          final u = t / every % 1, high = _bounce(t, every);
          final hit = math.max(0.0, 1 - math.min(u, 1 - u) * 9) * 4;
          final face = Offset(size.width * .36, size.height * .74);
          paintRacket(canvas, face + Offset(12, 3 + hit), size.width * .3,
              -1.08, .1, 1.3 + math.sin(t * .9) * .05);
          paintGroundShadow(canvas, face, 17 - high * 5, 7 - high * 2, .32 - high * .16);
          paintBall(canvas, face + Offset(0, hit - 16 - high * size.height * .4), 18,
              turnX: t * 3.4, turnY: t * 1.7, glow: true);
        },
      );
}

class BouncingBall extends StatelessWidget {
  const BouncingBall({super.key, this.size = const Size(92, 122), this.radius = 25});
  final Size size;
  final double radius;

  @override
  Widget build(BuildContext context) => MovingPicture(
        size: size,
        paint: (canvas, size, t) {
          final u = t / 1.25 % 1, high = _bounce(t, 1.25);
          final ground = Offset(size.width / 2, size.height - 12);
          paintGroundShadow(canvas, ground, radius * (1 - high * .24), radius * (.24 - high * .08), .5 - high * .25);
          // It gives a little when it lands.
          final flat = math.max(0.0, .1 - math.min(u, 1 - u)) * 1.4;
          canvas
            ..save()
            ..translate(ground.dx, ground.dy)
            ..scale(1 + flat, 1 - flat);
          paintBall(canvas, Offset(0, -radius - high * (size.height - 24 - radius * 2)), radius,
              turnX: .5 + t * 1.8, turnY: t * 1.1);
          canvas.restore();
        },
      );
}

class TurningRacket extends StatelessWidget {
  const TurningRacket({super.key, this.size = const Size(100, 130), this.look = RacketLook.tile});
  final Size size;
  final RacketLook look;

  @override
  Widget build(BuildContext context) => MovingPicture(
        size: size,
        paint: (canvas, size, t) => paintRacket(
            canvas, Offset(size.width * .54, size.height * .46), size.height * .27,
            -.16 + math.sin(t * .9) * .1, math.sin(t * 1.1) * .75, -.42, look: look),
      );
}

class TurningTrophy extends StatelessWidget {
  const TurningTrophy({super.key, this.size = const Size(78, 86), this.shine = false});
  final Size size;

  /// Whether light comes from behind it.
  final bool shine;

  @override
  Widget build(BuildContext context) => MovingPicture(
        size: size,
        paint: (canvas, size, t) {
          final middle = size.center(Offset.zero), r = size.height / 2.75;
          if (shine) {
            canvas.drawCircle(middle, r * 2, Paint()
              ..shader = RadialGradient(colors: [
                AppColors.warn.withValues(alpha: .5),
                AppColors.warn.withValues(alpha: 0),
              ]).createShader(Rect.fromCircle(center: middle, radius: r * 2)));
          }
          paintTrophy(canvas, middle, r, math.sin(t * .8) * .7);
        },
      );
}

/// Balls raining down slowly, over a whole page.
class FallingBalls extends StatelessWidget {
  const FallingBalls({super.key});

  static final _random = math.Random(13);
  static final _balls = [
    for (var i = 0; i < 16; i++)
      (
        x: _random.nextDouble() * .16 + (i.isEven ? 0 : .84), // beside the words
        from: _random.nextDouble(),
        speed: .07 + _random.nextDouble() * .07,
        r: 6 + _random.nextDouble() * 9,
      ),
  ];

  @override
  Widget build(BuildContext context) => MovingPicture(
        size: Size.infinite,
        paint: (canvas, size, t) {
          for (final b in _balls) {
            final y = (b.from + t * b.speed) % 1.1 - .05;
            paintBall(canvas, Offset(b.x * size.width, y * size.height), b.r,
                turnX: t * 2 + b.from * 6, turnY: t + b.r);
          }
        },
      );
}

/// How far along something is, with a ball that rolls to the end of the bar.
class BallBar extends StatelessWidget {
  const BallBar({super.key, required this.value, this.steps});

  /// From 0 to 1.
  final double value;

  /// Marks this many steps along the bar.
  final int? steps;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: 24,
          width: double.infinity,
          child: TweenAnimationBuilder(
            tween: Tween(begin: 0.0, end: value.clamp(0.0, 1.0)),
            duration: Duration(milliseconds: movesIn(context) ? 900 : 0),
            curve: Curves.easeOutCubic,
            builder: (context, at, _) => CustomPaint(
              painter: ScenePainter((canvas, size) {
                const r = 11.0, half = 5.0;
                final y = size.height / 2, x = mix(r, size.width - r, at);
                final all = RRect.fromLTRBR(0, y - half, size.width, y + half, const Radius.circular(half));
                canvas.drawRRect(all, Paint()..color = const Color(0x8C0A1234));
                for (var i = 1; i <= (steps ?? 0); i++) {
                  canvas.drawCircle(Offset(mix(r, size.width - r, i / steps!), y), 2,
                      Paint()..color = const Color(0x8CFFFFFF));
                }
                canvas.drawRRect(
                    RRect.fromLTRBR(0, y - half, x, y + half, const Radius.circular(half)),
                    Paint()
                      ..shader = const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [AppColors.ballSoft, AppColors.ballDeep],
                      ).createShader(all.outerRect));
                paintBall(canvas, Offset(x, y), r, turnX: .4, turnY: x / r);
              }),
            ),
          ),
        ),
      );
}

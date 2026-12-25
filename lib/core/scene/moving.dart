import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Whether anything may move by itself. Off in most tests, which wait for the
/// screen to come to rest.
bool scenesMove = true;

bool movesIn(BuildContext context) => scenesMove && !MediaQuery.disableAnimationsOf(context);

/// Time for a drawing that keeps moving, in seconds. It stands still while the
/// drawing is off the screen, under another page, or when the phone is set to
/// reduce motion.
mixin SceneTime<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  /// Where a drawing that may not move stands.
  final time = ValueNotifier<double>(2.2);
  Ticker? _ticker;
  Duration _last = Duration.zero;
  bool _seen = true;
  int _ticks = 0;

  bool get moving => _ticker?.isActive ?? false;

  /// Called for every frame, before [time] changes.
  void onTick(double dt) {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final move = movesIn(context);
    if (move && !moving) {
      _last = Duration.zero;
      (_ticker ??= createTicker(_tick)).start();
    } else if (!move && moving) {
      _ticker!.stop();
    }
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    if (_ticks++ % 12 == 0) _seen = _onScreen();
    if (!_seen) return;
    onTick(dt);
    time.value += dt;
  }

  bool _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final area = box.localToGlobal(Offset.zero) & box.size;
    return area.overlaps(Offset.zero & MediaQuery.sizeOf(context));
  }

  @override
  void dispose() {
    _ticker?.dispose();
    time.dispose();
    super.dispose();
  }
}

/// A drawing that keeps moving: [paint] gets the time in seconds.
class MovingPicture extends StatefulWidget {
  const MovingPicture({super.key, required this.size, required this.paint, this.repaint});

  final Size size;
  final void Function(Canvas canvas, Size size, double t) paint;

  /// Also redraws when this changes.
  final Listenable? repaint;

  @override
  State<MovingPicture> createState() => _MovingPictureState();
}

class _MovingPictureState extends State<MovingPicture>
    with SingleTickerProviderStateMixin, SceneTime {
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              size: widget.size,
              painter: ScenePainter(
                (canvas, size) => widget.paint(canvas, size, time.value),
                repaint: Listenable.merge([time, widget.repaint]),
              ),
            ),
          ),
        ),
      );
}

/// Draws with a function, again whenever [repaint] says so.
class ScenePainter extends CustomPainter {
  ScenePainter(this.draw, {super.repaint});
  final void Function(Canvas canvas, Size size) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(ScenePainter old) => true;
}

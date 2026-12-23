import 'package:flutter/widgets.dart';

/// Where the system share sheet should point: the tapped widget, whose
/// [context] this is. Pass it as `sharePositionOrigin` every time. iPads, and
/// iPhones from iOS 26, refuse to share without a spot inside the screen.
Rect shareOrigin(BuildContext context) {
  final view = View.of(context);
  final screen = Offset.zero & view.physicalSize / view.devicePixelRatio;
  final box = context.findRenderObject()! as RenderBox;
  // A little inside the edges, because rounding could put a widget that
  // touches the edge just outside.
  final origin = (box.localToGlobal(Offset.zero) & box.size).intersect(screen.deflate(1));
  return origin.width > 0 && origin.height > 0
      ? origin
      : Rect.fromCircle(center: screen.center, radius: 1);
}

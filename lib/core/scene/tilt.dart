import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'moving.dart';

/// Leans a card back as it nears the edge of the list it scrolls in.
class TiltOnScroll extends StatefulWidget {
  const TiltOnScroll({super.key, required this.child});
  final Widget child;

  @override
  State<TiltOnScroll> createState() => _TiltOnScrollState();
}

class _TiltOnScrollState extends State<TiltOnScroll> {
  @override
  void initState() {
    super.initState();
    // Where the card is, is only known once it has been laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final scroll = Scrollable.maybeOf(context);
    if (scroll == null || !movesIn(context)) return widget.child;
    return AnimatedBuilder(
      animation: scroll.position,
      child: widget.child,
      builder: (context, child) => Transform(
        alignment: Alignment.center,
        transform: _lean(context, scroll.position),
        child: child,
      ),
    );
  }

  Matrix4 _lean(BuildContext context, ScrollPosition list) {
    final lean = Matrix4.identity()..setEntry(3, 2, 1 / 900);
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || !list.hasViewportDimension) return lean;
    final start = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset - list.pixels;
    final view = list.viewportDimension;
    if (list.axis == Axis.horizontal) {
      final off = ((start + box.size.width / 2) / view - .5).clamp(-1.0, 1.0);
      return lean..rotateY(off * .42);
    }
    // Only near the top and the bottom, so that what is being read is flat.
    final over = (-start / box.size.height).clamp(0.0, 1.0);
    final under = ((start + box.size.height - view + 40) / 260).clamp(0.0, 1.0);
    final size = 1 - over * .08 - under * .03;
    return lean
      ..rotateX(under * .3 - over * .5)
      ..scaleByDouble(size, size, 1, 1);
  }
}

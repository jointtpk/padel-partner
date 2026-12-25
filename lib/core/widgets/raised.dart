import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A button or card with a thick lower edge, standing off the page. With
/// [onTap] it goes down while it is pressed.
class Raised extends StatefulWidget {
  const Raised({
    super.key,
    required this.child,
    this.onTap,
    this.color = Colors.white,
    this.radius = 18,
    this.depth = 5,
    this.padding = EdgeInsets.zero,
    this.label,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final double radius;

  /// How far it stands off the page. The edge is part of its height.
  final double depth;
  final EdgeInsetsGeometry padding;

  /// For screen readers, when the child has no words of its own.
  final String? label;

  @override
  State<Raised> createState() => _RaisedState();
}

class _RaisedState extends State<Raised> {
  bool _down = false;

  void _press(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final (Color light, Color edge) = switch (color) {
      AppColors.ball => (const Color(0xFFE2F68C), const Color(0xFF8FAE2B)),
      AppColors.ink => (const Color(0xFF2B3969), const Color(0xFF070C1F)),
      AppColors.blue800 => (AppColors.blue700, const Color(0xFF1E3A94)),
      AppColors.hot => (const Color(0xFFDB5B42), const Color(0xFF8E2C19)),
      Colors.white => (Colors.white, const Color(0xFFCFD6E8)),
      _ => (color, Color.lerp(color, AppColors.ink, .28)!),
    };
    final dark = color.computeLuminance() < .3;
    final depth = widget.depth, left = _down ? 1.0 : depth;
    final corners = BorderRadius.circular(widget.radius);
    final body = Padding(
      padding: EdgeInsets.only(bottom: depth),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, depth - left, 0),
        decoration: BoxDecoration(
          borderRadius: corners,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [light, color],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withValues(alpha: dark ? .26 : .14),
              blurRadius: 4 + left * 3.4,
              offset: Offset(0, left * 2.4),
            ),
            BoxShadow(color: edge, offset: Offset(0, left)),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: _Shine(widget.radius, dark ? .3 : .8),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
    if (widget.onTap == null) return body;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.onTap,
        child: body,
      ),
    );
  }
}

/// The light on the upper edge.
class _Shine extends CustomPainter {
  const _Shine(this.radius, this.strength);
  final double radius, strength;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: strength), Colors.white.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, 12)));

  @override
  bool shouldRepaint(_Shine old) => old.radius != radius || old.strength != strength;
}

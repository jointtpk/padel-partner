import 'package:flutter/material.dart';

import '../navigation.dart';

/// Round icon button at the 44pt minimum touch size, with a spoken [label]
/// for screen readers because the icon has no visible text.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.background,
    this.foreground = Colors.white,
    this.border,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? background;
  final Color foreground;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: background ?? Colors.white.withOpacity(0.14),
              shape: BoxShape.circle,
              border: border,
            ),
            child: Icon(icon, color: foreground, size: 18),
          ),
        ),
      );
}

/// The back button used in the dark headers. Shows nothing when there is
/// nothing to go back to, unless [onTap] goes back within the page itself.
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (onTap == null && !(ModalRoute.of(context)?.canPop ?? false)) {
      return const SizedBox.shrink();
    }
    return CircleIconButton(
      icon: Icons.arrow_back_ios_new_rounded,
      label: 'Back',
      onTap: onTap ?? goBack,
    );
  }
}

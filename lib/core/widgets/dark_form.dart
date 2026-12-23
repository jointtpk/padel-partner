import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// Label above a field, as on the app's other navy forms.
class DarkLabel extends StatelessWidget {
  const DarkLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: AppFonts.mono(10,
                color: Colors.white.withOpacity(0.55), letterSpacing: 0.2)),
      );
}

/// See-through panel used on navy pages.
class DarkPanel extends StatelessWidget {
  const DarkPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 14,
    this.borderColor,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(radius),
          border:
              Border.all(color: borderColor ?? Colors.white.withOpacity(0.12)),
        ),
        child: child,
      );
}

class DarkField extends StatelessWidget {
  const DarkField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.enabled = true,
    this.autofocus = false,
    this.isCode = false,
    this.hasError = false,
    this.keyboardType,
    this.formatters,
    this.onSubmitted,
  });

  final TextEditingController controller;

  /// Read out by screen readers. The visible label is a [DarkLabel].
  final String label;
  final String hint;
  final bool enabled;
  final bool autofocus;

  /// A coupon code: capitals, spaced out, no autocorrect.
  final bool isCode;
  final bool hasError;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: DarkPanel(
          padding: EdgeInsets.zero,
          borderColor: hasError ? AppColors.hotSoft : null,
          child: TextField(
            controller: controller,
            enabled: enabled,
            autofocus: autofocus,
            autocorrect: !isCode,
            enableSuggestions: !isCode,
            textCapitalization: isCode
                ? TextCapitalization.characters
                : TextCapitalization.sentences,
            keyboardType: keyboardType,
            inputFormatters: formatters,
            onSubmitted: onSubmitted,
            cursorColor: AppColors.ball,
            style: AppFonts.body(15,
                color: Colors.white,
                weight: isCode ? FontWeight.w600 : FontWeight.w400,
                letterSpacing: isCode ? 1.5 : null),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle:
                  AppFonts.body(15, color: Colors.white.withOpacity(0.40)),
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
        ),
      );
}

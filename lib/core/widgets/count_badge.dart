import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// How many are new, in a small red pill.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Container(
        height: 20,
        constraints: const BoxConstraints(minWidth: 20),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: AppColors.hot,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            count > 9 ? '9+' : '$count',
            textScaler: TextScaler.noScaling,
            style: AppFonts.mono(9, color: Colors.white, weight: FontWeight.w700),
          ),
        ),
      );
}

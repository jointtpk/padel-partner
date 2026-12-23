import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../services/plan_service.dart';
import '../theme/tokens.dart';

/// Explains that this month's free allowance for [action] is used up.
void showPlanLimitSheet(LimitedAction action) {
  final n = action.freePerMonth;
  final used = switch (action) {
    LimitedAction.host => "You've hosted $n games this month",
    LimitedAction.join => "You've joined $n games this month",
    LimitedAction.chat => "You've started $n new chats this month",
  };
  showProSheet(
    used,
    "That's the limit on the free plan. It resets on the 1st, or you "
    'can go Pro and play without limits.',
  );
}

/// Explains something that Pro is needed for.
void showProSheet(String title, String body) {
  Get.bottomSheet<void>(
    SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: AppFonts.display(20, color: AppColors.ink, letterSpacing: -0.4)),
            const SizedBox(height: 8),
            Text(
              body,
              style: AppFonts.body(14, color: AppColors.ink.withOpacity(0.65), height: 1.4),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                Get.back();
                Get.toNamed(Routes.subscription);
              },
              child: Text('See Pro',
                  style: AppFonts.body(15, color: Colors.white, weight: FontWeight.w700)),
            ),
            TextButton(
              onPressed: Get.back,
              child: Text('Not now',
                  style: AppFonts.body(14, color: AppColors.ink.withOpacity(0.65))),
            ),
          ],
        ),
      ),
    ),
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
  );
}

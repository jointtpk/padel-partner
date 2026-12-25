import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../services/billing_service.dart';
import '../services/plan_service.dart';
import '../theme/tokens.dart';
import '../navigation.dart';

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
    notOnSale: "That's the limit for now. It resets on the 1st.",
  );
}

/// Explains something that Pro is needed for. While Pro isn't on sale it only
/// says [notOnSale], without offering Pro.
void showProSheet(String title, String body, {required String notOnSale}) {
  final onSale = BillingService.instance.isProOnSale;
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
              onSale ? body : notOnSale,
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
                goBack();
                if (onSale) Get.toNamed(Routes.subscription);
              },
              child: Text(onSale ? 'See Pro' : 'OK',
                  style: AppFonts.body(15, color: Colors.white, weight: FontWeight.w700)),
            ),
            if (onSale)
              TextButton(
                onPressed: goBack,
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

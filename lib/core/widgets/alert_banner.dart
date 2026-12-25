import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../services/push_service.dart';
import '../theme/tokens.dart';

/// Whether something happened just now, rather than while the app was closed.
/// Allows for a phone clock that is a little off.
bool isRecent(DateTime at) =>
    DateTime.now().difference(at).abs() < const Duration(minutes: 2);

/// Shows news at the top of the screen while the app is open. Phones don't
/// show a push notification then.
void showAlertBanner(String title, String body, VoidCallback onTap) {
  final state = WidgetsBinding.instance.lifecycleState;
  if (Get.overlayContext == null ||
      (state != null && state != AppLifecycleState.resumed)) {
    return;
  }
  PushService.instance.playTone();
  // Only the latest, instead of a queue that takes minutes to get through.
  if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
  Get.snackbar(
    '',
    '',
    titleText: Text(title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.display(14, color: AppColors.ink)),
    messageText: Text(body,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
    icon: const Icon(Icons.notifications_rounded, color: AppColors.ink),
    backgroundColor: AppColors.ball,
    borderRadius: 14,
    margin: const EdgeInsets.all(16),
    duration: const Duration(seconds: 4),
    onTap: (_) {
      Get.closeCurrentSnackbar();
      onTap();
    },
  );
}

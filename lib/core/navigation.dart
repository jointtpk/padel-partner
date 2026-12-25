import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/routes.dart';

/// Closes the page, sheet or dialog on top, if there is anything under it.
///
/// Use this instead of [Get.back], which only closes the message at the top
/// of the screen while one is showing, so that the button seems dead.
void goBack<T>([T? result]) {
  final navigator = Get.key.currentState;
  if (navigator != null && navigator.canPop()) navigator.pop<T>(result);
}

bool _isHome(Route<dynamic> route) => route.settings.name == Routes.home;

/// Opens [page] directly on top of home, closing everything in between, so
/// that going back always ends at home.
void openOverHome(String page, {Object? arguments}) =>
    Get.offNamedUntil(page, _isHome, arguments: arguments);

final _running = <Object>{};

/// Runs [action], unless the last one with this [key] is still running. For
/// buttons that take a moment and have no loading state of their own.
Future<void> onlyOnce(Object key, Future<void> Function() action) async {
  if (!_running.add(key)) return;
  try {
    await action();
  } finally {
    _running.remove(key);
  }
}

/// Covers the screen with a spinner while [action] runs, so that nothing can
/// be pressed twice. [action] may replace all pages, which removes it too.
Future<T> whileBusy<T>(Future<T> Function() action) async {
  final spinner = DialogRoute<void>(
    context: Get.key.currentContext!,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  final navigator = Get.key.currentState!..push(spinner);
  try {
    return await action();
  } finally {
    if (spinner.isActive) navigator.removeRoute(spinner);
  }
}

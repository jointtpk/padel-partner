import 'package:flutter/material.dart';
import 'package:get/get.dart';

String? _showing;

/// Whether to show [text] now. Pressing a button again while its message is
/// still there does nothing, instead of lining up the same message many times.
/// A different message takes the place of the one that is showing.
bool _isNew(String text) {
  if (Get.isSnackbarOpen) {
    if (_showing == text) return false;
    Get.closeCurrentSnackbar();
  }
  _showing = text;
  return true;
}

String _textOf(Widget? w) => w is Text ? w.data ?? '' : '';

void _close(GetSnackBar _) => Get.closeCurrentSnackbar();

/// [Get.snackbar] that never repeats itself, and goes away when tapped.
void showMessage(
  String title,
  String message, {
  Widget? titleText,
  Widget? messageText,
  Color? colorText,
  Color? backgroundColor,
  double? borderRadius,
  EdgeInsets? margin,
  Duration? duration = const Duration(seconds: 3),
  SnackPosition? snackPosition,
  TextButton? mainButton,
}) {
  if (!_isNew([title, message, _textOf(titleText), _textOf(messageText)].join('\n'))) return;
  Get.snackbar(
    title,
    message,
    titleText: titleText,
    messageText: messageText,
    colorText: colorText,
    backgroundColor: backgroundColor,
    borderRadius: borderRadius,
    margin: margin,
    duration: duration,
    snackPosition: snackPosition,
    mainButton: mainButton,
    onTap: _close,
  );
}

/// [Get.rawSnackbar] that never repeats itself, and goes away when tapped.
void showNote({
  String? message,
  Widget? messageText,
  Color backgroundColor = const Color(0xFF303030),
  double borderRadius = 0,
  EdgeInsets margin = EdgeInsets.zero,
  Duration? duration = const Duration(seconds: 3),
  SnackPosition snackPosition = SnackPosition.BOTTOM,
}) {
  if (!_isNew(message ?? _textOf(messageText))) return;
  Get.rawSnackbar(
    message: message,
    messageText: messageText,
    backgroundColor: backgroundColor,
    borderRadius: borderRadius,
    margin: margin,
    duration: duration,
    snackPosition: snackPosition,
    onTap: _close,
  );
}

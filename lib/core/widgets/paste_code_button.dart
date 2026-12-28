import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../messages.dart';
import '../theme/tokens.dart';

/// Takes a sign-in code that was copied from the email.
///
/// Android also hands over a copied code as soon as the player comes back from
/// their email app. An iPhone would ask "Allow Paste?" every time we looked, so
/// there we only look when the button is tapped.
class PasteCodeButton extends StatefulWidget {
  const PasteCodeButton({
    super.key,
    required this.busy,
    required this.controller,
    required this.onPaste,
    required this.onReturn,
  });

  final bool busy;

  /// The code boxes. A code found on the way back never replaces what's there.
  final TextEditingController controller;

  /// The player tapped the button and this code was copied.
  final ValueChanged<String> onPaste;

  /// The player came back with this code copied. It may be an old one, so it
  /// must not be sent before they tap.
  final ValueChanged<String> onReturn;

  /// The code in copied [text], or null if it holds anything else.
  static String? codeIn(String? text) {
    final digits = text?.replaceAll(RegExp(r'[\s-]'), '') ?? '';
    return RegExp(r'^[0-9]{6}$').hasMatch(digits) ? digits : null;
  }

  @override
  State<PasteCodeButton> createState() => _PasteCodeButtonState();
}

class _PasteCodeButtonState extends State<PasteCodeButton> {
  late final AppLifecycleListener _lifecycle;

  /// Already handed over once, so clearing a wrong code doesn't bring it back.
  String? _used;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _look);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<String?> _copied() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      return PasteCodeButton.codeIn(data?.text);
    } on PlatformException {
      return null; // the phone refused
    }
  }

  Future<void> _look() async {
    if (defaultTargetPlatform != TargetPlatform.android || kIsWeb) return;
    final code = await _copied();
    if (!mounted || code == null || code == _used) return;
    if (widget.busy || widget.controller.text.isNotEmpty) return;
    _used = code;
    widget.onReturn(code);
  }

  Future<void> _paste() async {
    final code = await _copied();
    if (!mounted || widget.busy) return;
    if (code == null) {
      showNote(message: 'Copy the 6-digit code from the email first.');
      return;
    }
    _used = code;
    widget.onPaste(code);
  }

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: widget.busy ? null : _paste,
      icon: const Icon(Icons.content_paste_rounded, size: 16),
      label: const Text('Paste code'),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.ball,
        disabledForegroundColor: Colors.white.withOpacity(0.40),
        textStyle: AppFonts.body(14, weight: FontWeight.w700),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: Colors.white.withOpacity(0.08),
        shape: const StadiumBorder(),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Sends the sign-in code again. Counts down first, also after each new code,
/// so that pressing it repeatedly can't send one email after another.
class ResendCodeButton extends StatefulWidget {
  const ResendCodeButton({super.key, required this.busy, required this.onResend});

  final bool busy;

  /// Returns whether a new code was sent.
  final Future<bool> Function() onResend;

  static const wait = 30;

  @override
  State<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends State<ResendCodeButton> {
  Timer? _timer;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    _countDown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _countDown() {
    _left = ResendCodeButton.wait;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _left--);
      if (_left == 0) timer.cancel();
    });
  }

  Future<void> _resend() async {
    if (await widget.onResend() && mounted) setState(_countDown);
  }

  @override
  Widget build(BuildContext context) {
    final ready = !widget.busy && _left == 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: ready ? _resend : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Text(
          widget.busy
              ? 'PLEASE WAIT…'
              : ready
                  ? 'RESEND CODE'
                  : 'RESEND CODE IN ${_left}S',
          style: AppFonts.mono(11,
                  color: ready ? AppColors.ball : Colors.white.withOpacity(0.60),
                  letterSpacing: 0.15)
              .copyWith(decoration: ready ? TextDecoration.underline : null),
        ),
      ),
    );
  }
}

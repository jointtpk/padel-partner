import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pinput/pinput.dart';

import '../../app/controllers/app_controller.dart';
import '../../app/routes.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/backend_service.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/user_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/messages.dart';
import '../../core/widgets/paste_code_button.dart';
import '../../core/widgets/resend_code_button.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  int _step = 1; // 1 = enter email, 2 = enter code
  bool _loading = false;
  String _error = '';

  /// From the email's link, or found copied. A typed code signs in by itself,
  /// this one doesn't.
  String? _linkCode;

  @override
  void initState() {
    super.initState();
    DeepLinkService.instance.addCodePage(_fillCode);
  }

  bool _fillCode(String code) {
    if (_loading) return true;
    if (_step == 1) return false;
    setState(() {
      _linkCode = code;
      _otpCtrl.text = code;
      _error = '';
    });
    return true;
  }

  @override
  void dispose() {
    DeepLinkService.instance.removeCodePage(_fillCode);
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  /// Returns whether a code was sent.
  Future<bool> _sendCode() async {
    final email = _emailCtrl.text.trim();
    if (!_emailRe.hasMatch(email)) {
      setState(() => _error = 'Enter a valid email.');
      return false;
    }

    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      await AuthService.instance.requestCode(email);
      if (!mounted) return false;
      _otpCtrl.clear();
      setState(() => _step = 2);
      return true;
    } on BackendException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _resendCode() async {
    final sent = await _sendCode();
    if (sent) showNote(message: 'A new code is on its way.');
    return sent;
  }

  void _backToEmail() {
    if (_loading) return;
    setState(() {
      _step = 1;
      _error = '';
    });
  }

  Future<void> _verify() async {
    final code = _otpCtrl.text.trim();
    if (_loading) return;
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    final email = _emailCtrl.text.trim();
    setState(() {
      _loading = true;
      _error = '';
    });
    var error = '';
    try {
      final profile = await AuthService.instance.verifyCode(email, code);
      final player = await UserStorage.merge(email, profile);
      if (player == null) {
        await AuthService.instance.signOut();
        error = 'There is no account for this email yet. '
            'Tap "Create an account" below.';
      } else if (!await AppController.to.startSession(player)) {
        error = "Couldn't open your account. Check your connection and tap Resend.";
      }
    } on BackendException catch (e) {
      error = e.message;
    }
    if (mounted) {
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToEmail();
      },
      child: Scaffold(
      backgroundColor: AppColors.blue900,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        // Scrolls where the keyboard leaves too little room, on small phones.
        child: CustomScrollView(slivers: [SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top bar
              // Nothing to go back to from the email, as this is the first page.
              SizedBox(
                height: 40,
                child: _step == 1 ? null : Semantics(
                  button: true,
                  label: 'Back',
                  child: GestureDetector(
                    onTap: _backToEmail,
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withOpacity(0.12)),
                      ),
                      child: const Center(
                        child: Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),

              // Headline
              Text.rich(
                TextSpan(
                  text: 'Welcome\n',
                  style: AppFonts.display(34, color: Colors.white, height: 1.0),
                  children: [
                    TextSpan(text: 'back.', style: AppFonts.display(34, color: AppColors.ball)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _step == 1
                    ? 'Enter the email you signed up with — we\'ll send you a code.'
                    : 'We emailed a 6-digit code to ${_maskEmail(_emailCtrl.text.trim())}',
                style: AppFonts.body(13, color: Colors.white.withOpacity(0.65)),
              ),
              const SizedBox(height: 28),

              if (_step == 1) _buildEmailStep() else _buildCodeStep(),

              if (_error.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(_error, style: AppFonts.body(13, color: AppColors.hotSoft)),
              ],

              const Spacer(),

              GestureDetector(
                onTap: _loading
                    ? null
                    : (_step == 1 ? _sendCode : _verify),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    color: AppColors.ball,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(color: AppColors.ball.withOpacity(0.33), blurRadius: 28, offset: const Offset(0, 10)),
                    ],
                  ),
                  child: Center(
                    child: _loading
                        ? const SizedBox(
                            width: 20, height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(AppColors.ink),
                            ),
                          )
                        : Text(
                            _step == 1 ? 'Send code →' : 'Sign in →',
                            style: AppFonts.display(16, color: AppColors.ink, letterSpacing: 0.32),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: GestureDetector(
                  onTap: _loading ? null : () => Get.offAllNamed(Routes.signUp),
                  child: Text.rich(
                    TextSpan(
                      text: "New here? ",
                      style: AppFonts.body(13, color: Colors.white.withOpacity(0.55)),
                      children: [
                        TextSpan(
                          text: 'Create an account',
                          style: AppFonts.body(13, color: AppColors.ball, weight: FontWeight.w700)
                              .copyWith(decoration: TextDecoration.underline),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          ),
        )]),
      ),
    ));
  }

  Widget _buildEmailStep() {
    return TextField(
      controller: _emailCtrl,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      autofocus: true,
      style: AppFonts.body(15, color: Colors.white),
      onChanged: (_) {
        if (_error.isNotEmpty) setState(() => _error = '');
      },
      decoration: InputDecoration(
        hintText: 'you@email.com',
        hintStyle: AppFonts.body(15, color: Colors.white.withOpacity(0.40)),
        filled: true,
        fillColor: Colors.white.withOpacity(0.06),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.ball, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  Widget _buildCodeStep() {
    final theme = PinTheme(
      width: 46, height: 58,
      textStyle: AppFonts.display(26, color: Colors.white),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.12), width: 2),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Pinput(
            length: 6,
            controller: _otpCtrl,
            defaultPinTheme: theme,
            focusedPinTheme: theme.copyWith(
              decoration: theme.decoration!.copyWith(
                border: Border.all(color: AppColors.ball, width: 2),
              ),
            ),
            keyboardType: TextInputType.number,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onCompleted: (code) {
              if (code != _linkCode) _verify();
            },
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            PasteCodeButton(
              busy: _loading,
              controller: _otpCtrl,
              onPaste: (code) {
                _linkCode = null; // signs in by itself, like a typed code
                _otpCtrl.text = code;
              },
              onReturn: _fillCode,
            ),
            ResendCodeButton(busy: _loading, onResend: _resendCode),
          ],
        ),
      ],
    );
  }

  String _maskEmail(String e) {
    final at = e.indexOf('@');
    if (at <= 1) return e;
    final user = e.substring(0, at);
    final domain = e.substring(at);
    final shown = user.length <= 2 ? user : '${user[0]}${'•' * (user.length - 2)}${user[user.length - 1]}';
    return '$shown$domain';
  }
}

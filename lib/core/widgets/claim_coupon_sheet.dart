import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../services/backend_service.dart';
import '../services/coupon_service.dart';
import '../theme/tokens.dart';
import 'dark_form.dart';
import 'pp_button.dart';
import '../navigation.dart';

/// Asks for a coupon code and claims it.
void showClaimCouponSheet() => Get.bottomSheet<void>(
      const ClaimCouponSheet(),
      backgroundColor: AppColors.blue900,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    );

class ClaimCouponSheet extends StatefulWidget {
  const ClaimCouponSheet({super.key});

  @override
  State<ClaimCouponSheet> createState() => _ClaimCouponSheetState();
}

class _ClaimCouponSheetState extends State<ClaimCouponSheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  DateTime? _proUntil;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _claim() async {
    if (_busy) return;
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Enter your coupon code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final e = await CouponService.instance.claim(_code.text.trim());
      if (mounted) setState(() => _proUntil = e.expiresAt);
    } on BackendException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final until = _proUntil;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.20),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            ...until != null ? _done(until) : _form(),
          ],
        ),
      ),
    );
  }

  List<Widget> _form() => [
        ..._intro(
          'Claim coupon',
          'Pro starts as soon as you claim and ends by itself. You won\'t be '
              'charged.',
        ),
        const DarkLabel('COUPON CODE'),
        DarkField(
          controller: _code,
          label: 'Coupon code',
          hint: 'ABCD-2345',
          autofocus: true,
          enabled: !_busy,
          isCode: true,
          hasError: _error != null,
          onSubmitted: (_) => _claim(),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!,
                style: AppFonts.body(12, color: AppColors.hotSoft)),
          ),
        const SizedBox(height: 20),
        PPButton(
          variant: PPButtonVariant.ball,
          disabled: _busy,
          onTap: _claim,
          child: Text(_busy ? 'Claiming…' : 'Claim coupon'),
        ),
      ];

  List<Widget> _done(DateTime until) => [
        ..._intro(
          "You're on Pro ⭐",
          'Pro ends on ${DateFormat('d MMM yyyy, h:mm a').format(until.toLocal())}. '
              'It turns off by itself, and you won\'t be charged.',
        ),
        PPButton(
          variant: PPButtonVariant.ball,
          onTap: goBack,
          child: const Text('Done'),
        ),
      ];

  List<Widget> _intro(String title, String text) => [
        Text(title,
            style: AppFonts.display(22,
                color: Colors.white, letterSpacing: -0.4)),
        const SizedBox(height: 6),
        Text(text,
            style: AppFonts.body(13,
                color: Colors.white.withOpacity(0.60), height: 1.5)),
        const SizedBox(height: 18),
      ];
}

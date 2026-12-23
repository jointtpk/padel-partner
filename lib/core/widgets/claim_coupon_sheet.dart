import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../services/backend_service.dart';
import '../services/coupon_service.dart';
import '../theme/tokens.dart';

/// Asks for a coupon code and claims it.
void showClaimCouponSheet() => Get.bottomSheet<void>(
      const ClaimCouponSheet(),
      backgroundColor: Colors.white,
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
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: until != null ? _done(until) : _form(),
        ),
      ),
    );
  }

  List<Widget> _form() => [
        Text('Claim coupon',
            style: AppFonts.display(20, letterSpacing: -0.4)),
        const SizedBox(height: 8),
        Text(
          'Pro starts as soon as you claim and ends by itself. You won\'t be '
          'charged.',
          style: AppFonts.body(14,
              color: AppColors.ink.withOpacity(0.65), height: 1.4),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _code,
          autofocus: true,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _claim(),
          style: AppFonts.body(16, weight: FontWeight.w600, letterSpacing: 1.5),
          decoration: InputDecoration(
            labelText: 'Coupon code',
            errorText: _error,
            errorMaxLines: 3,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 16),
        _button(_busy ? 'Claiming…' : 'Claim coupon', _busy ? null : _claim),
      ];

  List<Widget> _done(DateTime until) => [
        Text("You're on Pro ⭐",
            style: AppFonts.display(20, letterSpacing: -0.4)),
        const SizedBox(height: 8),
        Text(
          'Pro ends on ${DateFormat('d MMM yyyy, h:mm a').format(until.toLocal())}. '
          'It turns off by itself, and you won\'t be charged.',
          style: AppFonts.body(14,
              color: AppColors.ink.withOpacity(0.65), height: 1.4),
        ),
        const SizedBox(height: 16),
        _button('Done', Get.back),
      ];

  Widget _button(String label, VoidCallback? onPressed) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onPressed,
        child: Text(label,
            style: AppFonts.body(15,
                color: Colors.white, weight: FontWeight.w700)),
      );
}

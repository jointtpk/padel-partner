import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/services/backend_service.dart';
import '../../core/services/coupon_service.dart';
import '../../core/theme/tokens.dart';

/// Where the owner of Padel Partner makes coupons. Only shown to the owner,
/// and the server refuses anyone else.
class CouponsScreen extends StatefulWidget {
  const CouponsScreen({super.key});

  @override
  State<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends State<CouponsScreen> {
  final _uses = TextEditingController(text: '1');
  final _note = TextEditingController();
  late DateTime _lastDay = _today.add(const Duration(days: 30));
  List<Coupon>? _coupons;
  bool _busy = false;
  String? _error;

  static DateTime get _today => DateUtils.dateOnly(DateTime.now());
  static String _date(DateTime d) => DateFormat('d MMM yyyy').format(d);

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  @override
  void dispose() {
    _uses.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final found = await CouponService.instance.list();
    if (mounted) setState(() => _coupons = found);
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on BackendException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    final uses = int.tryParse(_uses.text) ?? 0;
    if (uses < 1 || uses > 10000) {
      setState(() => _error = 'Choose between 1 and 10000 uses.');
      return;
    }
    await _run(() async {
      final made = await CouponService.instance.create(
        maxClaims: uses,
        // Through the end of the chosen day.
        expiresAt: DateTime(_lastDay.year, _lastDay.month, _lastDay.day + 1),
        note: _note.text.trim(),
      );
      if (!mounted) return;
      _note.clear();
      setState(() => _coupons = [made, ...?_coupons]);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _lastDay,
      firstDate: _today,
      lastDate: _today.add(const Duration(days: 364)),
      helpText: 'Last day to claim',
    );
    if (picked != null && mounted) setState(() => _lastDay = picked);
  }

  void _confirmStop(Coupon c) {
    Get.dialog<void>(AlertDialog(
      backgroundColor: Colors.white,
      title: Text('Stop ${c.displayCode}?'),
      content: const Text('Nobody else can claim it, and it can\'t be turned '
          'back on. Players who already claimed it keep their 14 days.'),
      actions: [
        TextButton(onPressed: Get.back, child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            Get.back();
            _run(() async {
              await CouponService.instance.stop(c.code);
              await _load();
            });
          },
          child: const Text('Stop coupon', style: TextStyle(color: AppColors.hot)),
        ),
      ],
    ));
  }

  Future<void> _copy(Coupon c) async {
    await Clipboard.setData(ClipboardData(text: c.displayCode));
    Get.rawSnackbar(message: '${c.displayCode} copied');
  }

  void _share(Coupon c) => Share.share(
        'Here\'s ${c.days} days of Padel Partner Pro: ${c.displayCode}\n'
        'In the Android app, open Profile, Settings, Subscription, then Claim '
        'coupon. Claim it by '
        '${_date(c.expiresAt.subtract(const Duration(seconds: 1)))}.',
      );

  @override
  Widget build(BuildContext context) {
    final coupons = _coupons;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        backgroundColor: AppColors.blue900,
        foregroundColor: Colors.white,
        title: Text('Coupons', style: AppFonts.display(18, color: Colors.white)),
      ),
      body: RefreshIndicator(
        onRefresh: () => _run(_load),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 24 + MediaQuery.of(context).padding.bottom),
          children: [
            _card([
              Text('New coupon', style: AppFonts.display(16)),
              const SizedBox(height: 4),
              Text('Gives each player 14 days of Pro.',
                  style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.65))),
              const SizedBox(height: 16),
              TextField(
                controller: _uses,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: _field('How many players can use it'),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: _field('Last day to claim')
                      .copyWith(suffixIcon: const Icon(Icons.calendar_today_outlined)),
                  child: Text(_date(_lastDay), style: AppFonts.body(14)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: _field('Note for yourself (optional)'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!,
                      style: AppFonts.body(13, color: AppColors.hot)),
                ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _busy ? null : _create,
                  child: Text(_busy ? 'Please wait…' : 'Generate coupon',
                      style: AppFonts.body(15,
                          color: Colors.white, weight: FontWeight.w700)),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Text(
              'These codes work in the Android app. Apple only allows its own '
              'codes on iPhone, which you make in App Store Connect.',
              style: AppFonts.body(12,
                  color: AppColors.ink.withOpacity(0.65), height: 1.4),
            ),
            const SizedBox(height: 20),
            if (coupons != null && coupons.isEmpty)
              Text('No coupons yet.',
                  style: AppFonts.body(14, color: AppColors.ink.withOpacity(0.65))),
            for (final c in coupons ?? const <Coupon>[]) ...[
              _couponCard(c),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }

  Widget _couponCard(Coupon c) {
    final now = DateTime.now();
    final active = c.isActive(now);
    final lastDay = _date(c.expiresAt.subtract(const Duration(seconds: 1)));
    final state = c.stopped
        ? 'Stopped'
        : !c.expiresAt.isAfter(now)
            ? 'Expired on $lastDay'
            : active
                ? 'Claim by $lastDay'
                : 'Fully used';
    return _card([
      Text(c.displayCode,
          style: AppFonts.display(20,
              letterSpacing: 1,
              color: active ? AppColors.ink : AppColors.ink.withOpacity(0.70))),
      const SizedBox(height: 4),
      Text('${c.claims} of ${c.maxClaims} used · $state',
          style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.65))),
      if (c.note.isNotEmpty)
        Text(c.note,
            style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.65))),
      if (active)
        Wrap(
          children: [
            TextButton(onPressed: () => _copy(c), child: const Text('Copy')),
            TextButton(onPressed: () => _share(c), child: const Text('Share')),
            TextButton(
              onPressed: _busy ? null : () => _confirmStop(c),
              child: const Text('Stop', style: TextStyle(color: AppColors.hot)),
            ),
          ],
        ),
    ]);
  }

  static InputDecoration _field(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  static Widget _card(List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kBorderRadius),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );
}

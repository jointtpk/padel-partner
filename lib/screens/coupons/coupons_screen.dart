import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/services/backend_service.dart';
import '../../core/services/coupon_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/dark_form.dart';
import '../../core/widgets/pp_button.dart';
import '../../core/widgets/share_origin.dart';
import '../../core/navigation.dart';
import '../../core/messages.dart';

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
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.ball,
            onPrimary: AppColors.ink,
            surface: AppColors.blue800,
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) setState(() => _lastDay = picked);
  }

  void _confirmStop(Coupon c) {
    Get.dialog<void>(AlertDialog(
      backgroundColor: AppColors.blue900,
      title: Text('Stop ${c.displayCode}?',
          style: AppFonts.display(20, color: Colors.white)),
      content: Text(
        'Nobody else can claim it, and it can\'t be turned back on. Players '
        'who already claimed it keep their 14 days.',
        style: AppFonts.body(13, color: Colors.white.withOpacity(0.70)),
      ),
      actions: [
        TextButton(
          onPressed: goBack,
          child: Text('Cancel',
              style: AppFonts.body(13, color: Colors.white.withOpacity(0.70))),
        ),
        TextButton(
          onPressed: () {
            goBack();
            _run(() async {
              await CouponService.instance.stop(c.code);
              await _load();
            });
          },
          child: Text('Stop coupon',
              style: AppFonts.body(13,
                  color: AppColors.hotSoft, weight: FontWeight.w700)),
        ),
      ],
    ));
  }

  Future<void> _copy(Coupon c) async {
    await Clipboard.setData(ClipboardData(text: c.displayCode));
    showNote(message: '${c.displayCode} copied');
  }

  void _share(BuildContext button, Coupon c) => onlyOnce(_share, () => Share.share(
        sharePositionOrigin: shareOrigin(button),
        'Here\'s ${c.days} days of Padel Partner Pro: ${c.displayCode}\n'
        'In the Android app, open Profile, Settings, then Claim '
        'coupon. Claim it by '
        '${_date(c.expiresAt.subtract(const Duration(seconds: 1)))}.',
      ));

  @override
  Widget build(BuildContext context) {
    final coupons = _coupons;
    final faded = Colors.white.withOpacity(0.60);
    return Scaffold(
      backgroundColor: AppColors.blue900,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  PageBackButton(),
                  const SizedBox(width: 14),
                  Text('Coupons',
                      style: AppFonts.display(22,
                          color: Colors.white, letterSpacing: -0.4)),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _run(_load),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                      20, 8, 20, 40 + MediaQuery.of(context).padding.bottom),
                  children: [
                    Text('Give players 14 days of Pro with a code.',
                        style: AppFonts.body(14, color: faded, height: 1.5)),
                    const SizedBox(height: 24),
                    const DarkLabel('HOW MANY PLAYERS CAN USE IT'),
                    DarkField(
                      controller: _uses,
                      label: 'How many players can use it',
                      hint: 'e.g. 50',
                      keyboardType: TextInputType.number,
                      formatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(5),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const DarkLabel('LAST DAY TO CLAIM'),
                    Semantics(
                      button: true,
                      label: 'Last day to claim',
                      child: GestureDetector(
                        onTap: _pickDate,
                        child: DarkPanel(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(_date(_lastDay),
                                    style: AppFonts.body(15,
                                        color: Colors.white)),
                              ),
                              Icon(Icons.calendar_today_outlined,
                                  size: 18, color: faded),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const DarkLabel('NOTE FOR YOURSELF (OPTIONAL)'),
                    DarkField(
                      controller: _note,
                      label: 'Note for yourself, optional',
                      hint: 'e.g. Launch week',
                      formatters: [LengthLimitingTextInputFormatter(60)],
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!,
                            style:
                                AppFonts.body(13, color: AppColors.hotSoft)),
                      ),
                    const SizedBox(height: 20),
                    PPButton(
                      variant: PPButtonVariant.ball,
                      disabled: _busy,
                      onTap: _create,
                      child: Text(_busy ? 'Please wait…' : 'Generate coupon'),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'These codes work in the Android app. Apple only allows '
                      'its own codes on iPhone, which you make in App Store '
                      'Connect.',
                      style: AppFonts.body(11, color: faded, height: 1.5),
                    ),
                    const SizedBox(height: 28),
                    Text('Your coupons',
                        style: AppFonts.display(16,
                            color: Colors.white, letterSpacing: -0.3)),
                    const SizedBox(height: 14),
                    if (coupons != null && coupons.isEmpty)
                      Text('No coupons yet.',
                          style: AppFonts.body(13, color: faded)),
                    for (final c in coupons ?? const <Coupon>[]) ...[
                      _couponCard(c),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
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
    final small = AppFonts.body(12, color: Colors.white.withOpacity(0.60));
    return DarkPanel(
      radius: 20,
      borderColor: active ? AppColors.ball.withOpacity(0.40) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.displayCode,
              style: AppFonts.display(20,
                  letterSpacing: 1,
                  color: active
                      ? AppColors.ball
                      : Colors.white.withOpacity(0.60))),
          const SizedBox(height: 4),
          Text('${c.claims} of ${c.maxClaims} used · $state', style: small),
          if (c.note.isNotEmpty) Text(c.note, style: small),
          if (active) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _pill('Copy', () => _copy(c), filled: true),
                Builder(builder: (button) => _pill('Share', () => _share(button, c))),
                _pill('Stop', () => _confirmStop(c), color: AppColors.hotSoft),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static Widget _pill(String label, VoidCallback onTap,
          {bool filled = false, Color color = Colors.white}) =>
      Semantics(
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            decoration: BoxDecoration(
              color: filled ? AppColors.ball : Colors.white.withOpacity(0.08),
              borderRadius: BorderRadius.circular(kBorderRadiusPill),
              border: Border.all(
                  color: filled
                      ? AppColors.ball
                      : Colors.white.withOpacity(0.14)),
            ),
            child: Text(label,
                style: AppFonts.body(12,
                    color: filled ? AppColors.ink : color,
                    weight: FontWeight.w700)),
          ),
        ),
      );
}

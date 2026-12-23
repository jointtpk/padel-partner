import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show ProductDetails;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/tokens.dart';
import '../../core/models/friend.dart';
import '../../core/legal_links.dart';
import '../../core/services/billing_service.dart';
import '../../core/services/coupon_service.dart';
import '../../core/services/plan_service.dart';
import '../../core/widgets/claim_coupon_sheet.dart';
import '../../app/controllers/app_controller.dart';

String get _storeName =>
    defaultTargetPlatform == TargetPlatform.iOS ? 'App Store' : 'Google Play';

bool _isAnnual(ProductDetails p) => p.id == BillingService.annualSku;

String _period(ProductDetails p) => _isAnnual(p) ? 'year' : 'month';

String _renewalTerms(ProductDetails p) =>
    'Padel Partner Pro costs ${p.price} a ${_period(p)}, charged through '
    '$_storeName. It renews automatically every ${_period(p)} at the same '
    'price until you cancel in your $_storeName subscriptions, at least 24 '
    'hours before it renews.';

// ─── Screen ───────────────────────────────────────────────────────────────────

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  bool _annual = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    BillingService.instance.loadProducts().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = AppController.to;
    final bottom = MediaQuery.of(context).padding.bottom;
    final top = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: AppColors.blue900,
      body: Obx(() {
        final sub = store.subscription.value;
        final isPro = sub.plan == 'pro';
        final products = BillingService.instance.products;
        final monthly = products[BillingService.monthlySku];
        final annual = products[BillingService.annualSku];
        final annualChosen = annual != null && (_annual || monthly == null);
        final selected = annualChosen ? annual : monthly;

        return Stack(
          children: [
            // Background glow
            Positioned(
              top: -80, right: -80,
              child: Container(
                width: 300, height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [AppColors.ball.withOpacity(0.12), Colors.transparent],
                  ),
                ),
              ),
            ),

            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, top + 12, 20, bottom + 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back
                  GestureDetector(
                    onTap: Get.back,
                    child: Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.10),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 16),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Hero
                  Text(
                    isPro ? 'You\'re on Pro 🎉' : 'Upgrade to Pro',
                    style: AppFonts.display(30, color: Colors.white, letterSpacing: -0.6),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isPro
                        ? 'Thanks for supporting Padel Partner. Play as much as you like.'
                        : 'Host, join and chat without monthly limits, and create tournaments. Cancel anytime.',
                    style: AppFonts.body(14, color: Colors.white.withOpacity(0.60), height: 1.5),
                  ),

                  const SizedBox(height: 32),

                  // Plan card
                  isPro
                      ? const _ProActiveCard()
                      : _PlanCard(
                          sub: sub,
                          monthly: monthly,
                          annual: annual,
                          annualChosen: annualChosen,
                          loading: _loading,
                          onChanged: (v) => setState(() => _annual = v),
                        ),

                  // Apple's codes only work once Pro is on sale in the App Store.
                  if (!isPro &&
                      (!CouponService.usesAppStoreCodes || products.isNotEmpty)) ...[
                    const SizedBox(height: 12),
                    const Center(child: _ClaimCouponLink()),
                  ],

                  const SizedBox(height: 28),

                  // Feature list
                  _FeatureList(isPro: isPro),

                  const SizedBox(height: 28),

                  // FAQ
                  _Faq(),

                  if (!isPro) ...[
                    if (selected != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _renewalTerms(selected),
                        style: AppFonts.body(11, color: Colors.white.withOpacity(0.55), height: 1.5),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Center(child: _RestorePurchasesLink()),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final (label, open) in [
                          ('Terms', LegalLinks.openTerms),
                          ('Privacy', LegalLinks.openPrivacy),
                        ])
                          TextButton(
                            onPressed: open,
                            child: Text(label,
                                style: AppFonts.body(12, color: Colors.white.withOpacity(0.70))),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // Sticky CTA
            if (!isPro && selected != null)
              Positioned(
                left: 0, right: 0, bottom: 0,
                child: _StickyUpgradeCta(product: selected, bottom: bottom),
              ),
          ],
        );
      }),
    );
  }
}

// ─── Plan card (trial/free users) ────────────────────────────────────────────

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.sub,
    required this.monthly,
    required this.annual,
    required this.annualChosen,
    required this.loading,
    required this.onChanged,
  });
  final Subscription sub;
  final ProductDetails? monthly;
  final ProductDetails? annual;
  final bool annualChosen;
  final bool loading;
  final ValueChanged<bool> onChanged;

  /// Whole percent saved by paying yearly, or null if there is no saving.
  int? get _saving {
    final m = monthly?.rawPrice, a = annual?.rawPrice;
    if (m == null || a == null || m <= 0) return null;
    final pct = ((1 - a / (m * 12)) * 100).floor();
    return pct > 0 ? pct : null;
  }

  @override
  Widget build(BuildContext context) {
    final product = annualChosen ? annual : monthly;
    final saving = _saving;

    return Column(
      children: [
        if (monthly != null && annual != null) ...[
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _ToggleOption(
                  label: 'Monthly',
                  active: !annualChosen,
                  onTap: () => onChanged(false),
                ),
                _ToggleOption(
                  label: saving == null ? 'Yearly' : 'Yearly  (save $saving%)',
                  active: annualChosen,
                  onTap: () => onChanged(true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.ball, width: 2),
            borderRadius: BorderRadius.circular(20),
            color: Colors.white.withOpacity(0.04),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.ball,
                  borderRadius: BorderRadius.circular(kBorderRadiusPill),
                ),
                child: Text('PRO', style: AppFonts.mono(10, color: AppColors.ink, letterSpacing: 0.6)),
              ),
              const SizedBox(height: 16),
              if (product != null)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 6,
                  children: [
                    Text(
                      product.price,
                      style: AppFonts.display(36, color: AppColors.ball, letterSpacing: -0.8),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        '/ ${_period(product)}',
                        style: AppFonts.body(14, color: Colors.white.withOpacity(0.50)),
                      ),
                    ),
                  ],
                )
              else
                Text(
                  loading
                      ? 'Getting prices…'
                      : 'Pro is not available right now. Please try again later.',
                  style: AppFonts.body(14, color: Colors.white.withOpacity(0.70), height: 1.4),
                ),
              if (sub.plan == 'trial') ...[
                const SizedBox(height: 8),
                Text(
                  'You have no limits for ${sub.daysLeft} more '
                  '${sub.daysLeft == 1 ? 'day' : 'days'}. Until then you only need Pro to create tournaments.',
                  style: AppFonts.body(12, color: AppColors.ball.withOpacity(0.75)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ToggleOption extends StatelessWidget {
  const _ToggleOption({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? Colors.white.withOpacity(0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: AppFonts.body(12,
                color: active ? Colors.white : Colors.white.withOpacity(0.40),
                weight: active ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Pro active card ─────────────────────────────────────────────────────────

class _ProActiveCard extends StatelessWidget {
  const _ProActiveCard();

  static String _status() {
    final e = PlanService.instance.entitlement.value;
    final until = e.expiresAt;
    if (until == null) return 'Active';
    final date = DateFormat('d MMM yyyy').format(until.toLocal());
    if (e.isFromCoupon) return 'From a coupon. Ends on $date';
    return e.autoRenews ? 'Renews on $date' : 'Ends on $date';
  }

  static Future<void> _manage() => launchUrl(
        Uri.parse(defaultTargetPlatform == TargetPlatform.iOS
            ? 'https://apps.apple.com/account/subscriptions'
            : 'https://play.google.com/store/account/subscriptions'
                '?package=pk.jointt.padelpartner'),
        mode: LaunchMode.externalApplication,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.blue800, AppColors.blue700],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.ball.withOpacity(0.40)),
      ),
      child: Row(
        children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: AppColors.ball, shape: BoxShape.circle),
            child: Center(child: Text('⭐', style: const TextStyle(fontSize: 24))),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Padel Partner Pro', style: AppFonts.display(16, color: Colors.white, letterSpacing: -0.3)),
                const SizedBox(height: 2),
                Obx(() => Text(_status(), style: AppFonts.body(12, color: Colors.white.withOpacity(0.55)))),
                Obx(() => PlanService.instance.entitlement.value.isFromCoupon
                    ? const SizedBox.shrink() // nothing to manage or cancel
                    : GestureDetector(
                        onTap: _manage,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('Manage or cancel',
                              style: AppFonts.body(12, color: AppColors.ball, weight: FontWeight.w600)),
                        ),
                      )),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.ball,
              borderRadius: BorderRadius.circular(kBorderRadiusPill),
            ),
            child: Text('ACTIVE', style: AppFonts.mono(9, color: AppColors.ink, letterSpacing: 0.5)),
          ),
        ],
      ),
    );
  }
}

// ─── Feature list ─────────────────────────────────────────────────────────────

class _FeatureList extends StatelessWidget {
  const _FeatureList({required this.isPro});
  final bool isPro;

  static final _features = [
    (icon: '🏟', title: 'Host as many games as you like', sub: 'Free plan: ${LimitedAction.host.freePerMonth} a month', pro: true),
    (icon: '🎾', title: 'Join as many games as you like', sub: 'Free plan: ${LimitedAction.join.freePerMonth} a month', pro: true),
    (icon: '💬', title: 'Start as many chats as you like', sub: 'Free plan: ${LimitedAction.chat.freePerMonth} new chats a month', pro: true),
    (icon: '🏆', title: 'Create tournaments', sub: 'With the draw, schedule and live scores', pro: true),
    (icon: '🏷', title: 'Pro badge', sub: 'A gold tick next to your name', pro: true),
    (icon: '🔍', title: 'Browse games', sub: 'Always free', pro: false),
    (icon: '📣', title: 'Enter and follow tournaments', sub: 'Always free', pro: false),
    (icon: '👥', title: 'Add friends', sub: 'Always free', pro: false),
    (icon: '📨', title: 'Reply in your chats', sub: 'Always free', pro: false),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What\'s included', style: AppFonts.display(16, color: Colors.white, letterSpacing: -0.3)),
        const SizedBox(height: 14),
        ..._features.map((f) => _FeatureRow(
          icon: f.icon,
          title: f.title,
          sub: f.sub,
          isPro: f.pro,
          unlocked: isPro || !f.pro,
        )),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.sub,
    required this.isPro,
    required this.unlocked,
  });

  final String icon;
  final String title;
  final String sub;
  final bool isPro;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: unlocked
                  ? (isPro ? AppColors.ball.withOpacity(0.12) : Colors.white.withOpacity(0.06))
                  : Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(child: Text(icon, style: const TextStyle(fontSize: 20))),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w600),
                ),
                Text(
                  sub,
                  style: AppFonts.body(11, color: Colors.white.withOpacity(0.60)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          unlocked
              ? Icon(Icons.check_circle_rounded, color: isPro ? AppColors.ball : Colors.white.withOpacity(0.30), size: 20)
              : const Icon(Icons.lock_outline_rounded, color: AppColors.ball, size: 18),
        ],
      ),
    );
  }
}

// ─── FAQ ─────────────────────────────────────────────────────────────────────

class _Faq extends StatelessWidget {
  const _Faq();

  static List<(String, String)> get _items => [
    ('Can I cancel anytime?', 'Yes. Cancel from your $_storeName subscriptions at any time. You keep access until the end of your billing period.'),
    ('What do new players get?', 'No limits for your first ${kTrialLength.inDays} days. After that you\'re on the free plan. You\'re never charged unless you subscribe.'),
    ('Is my payment secure?', 'Payments are processed entirely through $_storeName. We never store your card details.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('FAQ', style: AppFonts.display(16, color: Colors.white, letterSpacing: -0.3)),
        const SizedBox(height: 12),
        ..._items.map((item) => _FaqItem(q: item.$1, a: item.$2)),
      ],
    );
  }
}

class _FaqItem extends StatefulWidget {
  const _FaqItem({required this.q, required this.a});
  final String q;
  final String a;

  @override
  State<_FaqItem> createState() => _FaqItemState();
}

class _FaqItemState extends State<_FaqItem> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _open = !_open),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.09)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.q, style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w600)),
                ),
                Icon(
                  _open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  color: Colors.white.withOpacity(0.40),
                  size: 20,
                ),
              ],
            ),
            if (_open) ...[
              const SizedBox(height: 8),
              Text(widget.a, style: AppFonts.body(12, color: Colors.white.withOpacity(0.55), height: 1.5)),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Upgrade confirmation sheet ───────────────────────────────────────────────

void _showUpgradeConfirm(BuildContext context, ProductDetails product) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _UpgradeConfirmSheet(product: product),
  );
}

class _UpgradeConfirmSheet extends StatefulWidget {
  const _UpgradeConfirmSheet({required this.product});
  final ProductDetails product;

  @override
  State<_UpgradeConfirmSheet> createState() => _UpgradeConfirmSheetState();
}

class _UpgradeConfirmSheetState extends State<_UpgradeConfirmSheet> {
  bool _processing = false;
  StreamSubscription<PurchaseResult>? _resultSub;

  @override
  void dispose() {
    _resultSub?.cancel();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_processing) return;
    setState(() => _processing = true);
    HapticFeedback.mediumImpact();

    // The outcome arrives through the purchase stream, so listen first.
    final billing = BillingService.instance;
    _resultSub?.cancel();
    _resultSub = billing.results.listen((r) {
      if (!mounted) return;
      switch (r.kind) {
        case PurchaseResultKind.success:
          _onSuccess();
          break;
        case PurchaseResultKind.canceled:
          setState(() => _processing = false);
          break;
        case PurchaseResultKind.pending:
          setState(() => _processing = false);
          _showMessage('Payment pending',
              'Pro starts as soon as $_storeName confirms your payment.');
          break;
        case PurchaseResultKind.error:
          setState(() => _processing = false);
          _showError(r.message ?? 'Purchase failed.');
          break;
      }
    });

    final started = await billing.buy(widget.product.id);
    if (!started && mounted) setState(() => _processing = false);
  }

  void _onSuccess() {
    _resultSub?.cancel();
    Navigator.of(context).pop();
    Get.back();
    Get.snackbar(
      '',
      '',
      titleText: Text(
        "You're now on Pro! ⭐",
        style: AppFonts.display(14, color: AppColors.ink),
      ),
      messageText: Text('Your monthly limits are gone.',
          style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
      backgroundColor: AppColors.ball,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    );
  }

  void _showError(String msg) => _showMessage('Upgrade failed', msg);

  void _showMessage(String title, String msg) {
    Get.snackbar(
      '',
      '',
      titleText: Text(title,
          style: AppFonts.display(14, color: Colors.white)),
      messageText: Text(msg,
          style: AppFonts.body(12, color: Colors.white.withOpacity(0.85))),
      backgroundColor: AppColors.ink,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 4),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final p = widget.product;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottom + 20),
      decoration: const BoxDecoration(
        color: AppColors.blue900,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.20),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Text('Confirm upgrade',
              style: AppFonts.display(22, color: Colors.white, letterSpacing: -0.4)),
          const SizedBox(height: 6),
          Text(
            'You\'re subscribing to Padel Partner Pro. Payment is processed by $_storeName.',
            style: AppFonts.body(13, color: Colors.white.withOpacity(0.60), height: 1.5),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.10)),
            ),
            child: Column(
              children: [
                _SummaryRow(label: 'Plan', value: _isAnnual(p) ? 'Pro · Yearly' : 'Pro · Monthly'),
                const SizedBox(height: 10),
                _SummaryRow(label: 'Price', value: '${p.price} / ${_period(p)}'),
                const SizedBox(height: 10),
                _SummaryRow(label: 'Billed via', value: _storeName),
                const SizedBox(height: 10),
                _SummaryRow(label: 'Cancel', value: 'Anytime'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _renewalTerms(p),
            style: AppFonts.body(11, color: Colors.white.withOpacity(0.45), height: 1.5),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _processing ? null : () => Navigator.of(context).pop(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withOpacity(0.14)),
                    ),
                    child: Center(
                      child: Text('Cancel',
                          style: AppFonts.body(15,
                              color: Colors.white, weight: FontWeight.w600)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GestureDetector(
                  onTap: _processing ? null : _confirm,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: _processing
                          ? AppColors.ball.withOpacity(0.55)
                          : AppColors.ball,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: _processing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(AppColors.ink),
                              ),
                            )
                          : Text('Subscribe for ${p.price}',
                              style: AppFonts.body(15,
                                  color: AppColors.ink,
                                  weight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label,
            style: AppFonts.mono(11,
                color: Colors.white.withOpacity(0.45), letterSpacing: 0.4)),
        const Spacer(),
        Text(value,
            style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w600)),
      ],
    );
  }
}

// ─── Sticky upgrade CTA ───────────────────────────────────────────────────────

class _StickyUpgradeCta extends StatelessWidget {
  const _StickyUpgradeCta({required this.product, required this.bottom});
  final ProductDetails product;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottom + 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.blue900.withOpacity(0), AppColors.blue900],
          stops: const [0.0, 0.35],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.mediumImpact();
              _showUpgradeConfirm(context, product);
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 17),
              decoration: BoxDecoration(
                color: AppColors.ball,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ball.withOpacity(0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  'Get Pro for ${product.price} a ${_period(product)}',
                  style: AppFonts.body(16, color: AppColors.ink, weight: FontWeight.w700),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Secure payment via $_storeName',
            style: AppFonts.mono(9, color: Colors.white.withOpacity(0.30), letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }
}

// ─── Claim coupon link ───────────────────────────────────────────────────────

class _ClaimCouponLink extends StatelessWidget {
  const _ClaimCouponLink();

  static Future<void> _open() async {
    if (!CouponService.usesAppStoreCodes) return showClaimCouponSheet();
    try {
      // Pro then turns on like any purchase, through BillingService.
      await CouponService.instance.openAppStoreRedemption();
    } catch (e) {
      debugPrint('Offer code sheet error: $e');
      Get.rawSnackbar(message: "Couldn't open the App Store. Please try again.");
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: _open,
        icon: const Icon(Icons.confirmation_number_outlined,
            size: 18, color: AppColors.ball),
        label: Text(
          CouponService.usesAppStoreCodes
              ? 'Redeem App Store code'
              : 'Claim coupon',
          style: AppFonts.body(14, color: AppColors.ball, weight: FontWeight.w600),
        ),
      );
}

// ─── Restore purchases link ──────────────────────────────────────────────────
// Required by App Store review for any non-consumable / subscription product.

class _RestorePurchasesLink extends StatefulWidget {
  const _RestorePurchasesLink();

  @override
  State<_RestorePurchasesLink> createState() => _RestorePurchasesLinkState();
}

class _RestorePurchasesLinkState extends State<_RestorePurchasesLink> {
  bool _busy = false;

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);

    final result = await BillingService.instance.restorePurchases();

    if (!mounted) return;
    setState(() => _busy = false);

    if (result == null) {
      _toast('No previous purchases found.');
      return;
    }
    switch (result.kind) {
      case PurchaseResultKind.success:
        _toast('Purchases restored. Welcome back to Pro!');
        Get.back();
        break;
      case PurchaseResultKind.pending:
        _toast('Your payment is still being confirmed.');
        break;
      case PurchaseResultKind.canceled:
        _toast('No previous purchases found.');
        break;
      case PurchaseResultKind.error:
        _toast(result.message ?? 'Could not restore purchases.');
        break;
    }
  }

  void _toast(String msg) {
    Get.snackbar(
      '',
      '',
      titleText: Text('Restore purchases',
          style: AppFonts.display(13, color: Colors.white)),
      messageText: Text(msg,
          style: AppFonts.body(12, color: Colors.white.withOpacity(0.80))),
      backgroundColor: AppColors.ink,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _busy ? null : _restore,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_busy) ...[
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              _busy ? 'Restoring…' : 'Restore purchases',
              style: AppFonts.body(
                12,
                color: Colors.white.withOpacity(_busy ? 0.45 : 0.70),
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

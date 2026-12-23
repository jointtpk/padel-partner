import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/services/entitlement_service.dart';
import 'package:padel_partner/core/services/plan_service.dart';

void main() {
  final now = DateTime(2026, 12, 23, 12);

  test('new accounts have 23 days, then the free plan', () {
    const none = Entitlement(isPro: false);
    final start = planFor(none, now.add(kTrialLength), now);
    expect((start.plan, start.daysLeft), ('trial', 23));
    final last = planFor(none, now.add(const Duration(hours: 1)), now);
    expect((last.plan, last.daysLeft), ('trial', 1));
    expect(planFor(none, now, now).plan, 'free');
  });

  test('Pro wins over an ended trial', () {
    expect(planFor(const Entitlement(isPro: true), DateTime(2020), now).plan, 'pro');
  });

  test('Pro from a coupon ends on time, without news from the server', () {
    final end = now.add(const Duration(days: 14));
    final e = Entitlement(isPro: true, expiresAt: end, couponEndsAt: end);
    expect(e.isFromCoupon, isTrue);
    expect(planFor(e, now, now).plan, 'pro');
    expect(planFor(e, now, end).plan, 'free');
    final paid = Entitlement(
        isPro: true, expiresAt: end.add(const Duration(days: 9)), couponEndsAt: end);
    expect(paid.isFromCoupon, isFalse);
  });

  test('free limits are 2 hosted, 4 joined and 5 new chats', () {
    final u = MonthlyUsage('2026-12');
    for (final (action, limit) in [
      (LimitedAction.host, 2),
      (LimitedAction.join, 4),
      (LimitedAction.chat, 5),
    ]) {
      for (var i = 0; i < limit; i++) {
        expect(u.allows(action, 'new$i'), isTrue);
        u.add(action, 'new$i');
      }
      expect(u.allows(action, 'one more'), isFalse);
      expect(u.allows(action, 'new0'), isTrue, reason: 'already counted');
    }
  });

  test('usage survives saving and loading', () {
    final u = MonthlyUsage('2026-12')..add(LimitedAction.join, 'g1');
    final back = MonthlyUsage.fromMap(u.toMap());
    expect((back.month, back.used(LimitedAction.join)), ('2026-12', 1));
  });
}

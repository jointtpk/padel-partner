import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/services/backend_service.dart';
import 'package:padel_partner/core/services/coupon_service.dart';
import 'package:padel_partner/core/widgets/claim_coupon_sheet.dart';
import 'package:padel_partner/core/widgets/pp_button.dart';

void main() {
  final now = DateTime(2026, 12, 23, 12);
  Coupon coupon({int claims = 0, bool stopped = false, int days = 1}) => Coupon(
        code: 'ABCD2345',
        note: '',
        days: 14,
        claims: claims,
        maxClaims: 2,
        expiresAt: now.add(Duration(days: days)),
        stopped: stopped,
      );

  test('reads the list the server sends', () {
    final answer = BackendService.deepMap(<Object?, Object?>{
      'coupons': <Object?>[
        <Object?, Object?>{
          'code': 'ABCD2345', 'note': 'Launch', 'days': 14, 'claims': 1,
          'maxClaims': 5, 'expiresAt': 1798000000000, 'stopped': false,
        },
      ],
    });
    final c = Coupon.fromMap(
        (answer['coupons'] as List).single as Map<String, dynamic>);
    expect((c.displayCode, c.note, c.claims, c.maxClaims),
        ('ABCD-2345', 'Launch', 1, 5));
  });

  test('a coupon is active until it is used up, stopped or expired', () {
    expect(coupon(claims: 1).isActive(now), isTrue);
    expect(coupon(claims: 2).isActive(now), isFalse);
    expect(coupon(stopped: true).isActive(now), isFalse);
    expect(coupon(days: 0).isActive(now), isFalse);
  });

  test("only iPhones use Apple's codes", () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(CouponService.usesAppStoreCodes, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(CouponService.usesAppStoreCodes, isFalse);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('claiming nothing asks for a code', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ClaimCouponSheet())));
    await tester.tap(find.widgetWithText(PPButton, 'Claim coupon'));
    await tester.pump();
    expect(find.text('Enter your coupon code.'), findsOneWidget);
  });
}

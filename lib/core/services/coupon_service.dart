import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

import 'backend_service.dart';
import 'billing_service.dart';
import 'entitlement_service.dart';

/// A coupon as its owner sees it.
class Coupon {
  const Coupon({
    required this.code,
    required this.note,
    required this.days,
    required this.claims,
    required this.maxClaims,
    required this.expiresAt,
    required this.stopped,
  });

  factory Coupon.fromMap(Map<String, dynamic> m) => Coupon(
        code: m['code'] as String,
        note: m['note'] as String? ?? '',
        days: (m['days'] as num).toInt(),
        claims: (m['claims'] as num).toInt(),
        maxClaims: (m['maxClaims'] as num).toInt(),
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
            (m['expiresAt'] as num).toInt()),
        stopped: m['stopped'] as bool? ?? false,
      );

  final String code;
  final String note;
  final int days;
  final int claims;
  final int maxClaims;
  final DateTime expiresAt;
  final bool stopped;

  /// 'ABCD-2345', easier to read out and type. The server ignores the dash.
  String get displayCode => code.length == 8
      ? '${code.substring(0, 4)}-${code.substring(4)}'
      : code;

  bool isActive(DateTime now) =>
      !stopped && claims < maxClaims && expiresAt.isAfter(now);
}

/// Coupons that give Pro for 14 days. The server makes and checks the codes.
///
/// Apple doesn't allow an app to unlock features with its own codes (App
/// Review Guideline 3.1.1), so on iPhone players redeem App Store offer codes
/// instead. Those arrive as a purchase and are handled by [BillingService].
/// Setup: `store/listing/pro-subscription.md`.
class CouponService {
  CouponService._();
  static final CouponService instance = CouponService._();

  static bool get usesAppStoreCodes =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Claims [code] for the signed-in account. Throws [BackendException].
  Future<Entitlement> claim(String code) async => Entitlement.fromAnswer(
      await BackendService.instance.call('claimCoupon', {'code': code}));

  /// Opens Apple's own sheet for entering an offer code.
  Future<void> openAppStoreRedemption() => InAppPurchase.instance
      .getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>()
      .presentCodeRedemptionSheet();

  // Owner only. The server refuses everyone else.

  Future<Coupon> create({
    required int maxClaims,
    required DateTime expiresAt,
    String note = '',
  }) async =>
      Coupon.fromMap(await BackendService.instance.call('createCoupon', {
        'maxClaims': maxClaims,
        'expiresAt': expiresAt.millisecondsSinceEpoch,
        'note': note,
      }));

  Future<List<Coupon>> list() async {
    final answer = await BackendService.instance.call('listCoupons');
    return [
      for (final c in answer['coupons'] as List)
        Coupon.fromMap(c as Map<String, dynamic>),
    ];
  }

  Future<void> stop(String code) =>
      BackendService.instance.call('stopCoupon', {'code': code});
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'auth_service.dart';
import 'backend_service.dart';

/// What the signed-in account is entitled to, as decided by the server.
class Entitlement {
  const Entitlement({
    required this.isPro,
    this.expiresAt,
    this.productId,
    this.autoRenews = false,
    this.trialEndsAt,
    this.couponEndsAt,
    this.isOwner = false,
  });

  /// From `entitlements/{uid}`, which only the server can write.
  factory Entitlement.fromDoc(Map<String, dynamic> d, DateTime now) {
    final expires = (d['proExpiresAt'] as Timestamp?)?.toDate();
    return Entitlement(
      isPro: expires != null && expires.isAfter(now),
      expiresAt: expires,
      productId: d['productId'] as String?,
      autoRenews: d['autoRenews'] as bool? ?? false,
      trialEndsAt: (d['trialEndsAt'] as Timestamp?)?.toDate(),
      couponEndsAt: (d['couponEndsAt'] as Timestamp?)?.toDate(),
      isOwner: d['owner'] == true,
    );
  }

  /// From the answer of the server's purchase check.
  factory Entitlement.fromAnswer(Map<String, dynamic> m) {
    DateTime? at(String key) => m[key] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch((m[key] as num).toInt());
    return Entitlement(
      isPro: m['plan'] == 'pro',
      expiresAt: at('expiresAt'),
      productId: m['productId'] as String?,
      autoRenews: m['autoRenews'] as bool? ?? false,
      trialEndsAt: at('trialEndsAt'),
      couponEndsAt: at('couponEndsAt'),
    );
  }

  final bool isPro;
  final DateTime? expiresAt;
  final String? productId;
  final bool autoRenews;

  /// End of the new-account period without limits. Kept by the server per
  /// email, so neither reinstalling nor a new account restarts it.
  final DateTime? trialEndsAt;

  /// End of the last coupon claimed. [expiresAt] already includes it.
  final DateTime? couponEndsAt;

  /// Runs Padel Partner, so may make coupons. The server checks this itself.
  final bool isOwner;

  bool isProAt(DateTime now) =>
      isPro && (expiresAt == null || expiresAt!.isAfter(now));

  /// Pro lasts this long because of a coupon, not a subscription.
  bool get isFromCoupon => couponEndsAt != null && couponEndsAt == expiresAt;
}

class EntitlementService {
  EntitlementService._();
  static final EntitlementService instance = EntitlementService._();

  /// Has the server check [purchase] with Apple or Google and link it to the
  /// signed-in account. Throws [BackendException] if it can't be checked.
  Future<Entitlement> verifyPurchase(PurchaseDetails purchase) async =>
      Entitlement.fromAnswer(
          await BackendService.instance.call('verifyPurchase', {
        'platform':
            defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
        'proof': purchase.verificationData.serverVerificationData,
      }));

  /// Live entitlement of the signed-in account.
  Stream<Entitlement> watch() {
    final uid = AuthService.instance.uid;
    if (uid == null) return const Stream.empty();
    return FirebaseFirestore.instance
        .doc('entitlements/$uid')
        .snapshots()
        .where((s) => s.exists)
        .map((s) => Entitlement.fromDoc(s.data()!, DateTime.now()));
  }
}

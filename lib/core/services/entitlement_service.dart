import 'package:in_app_purchase/in_app_purchase.dart';

/// What the signed-in account is entitled to, as decided by the server.
class Entitlement {
  const Entitlement({
    required this.isPro,
    this.expiresAt,
    this.productId,
    this.autoRenews = false,
    this.trialEndsAt,
  });

  final bool isPro;
  final DateTime? expiresAt;
  final String? productId;
  final bool autoRenews;

  /// End of the new-account period without limits. Null until the server
  /// provides it.
  final DateTime? trialEndsAt;
}

/// Placeholder until the server-side purchase checks are merged. It never
/// grants Pro, so an unverified purchase can't unlock anything.
class EntitlementService {
  EntitlementService._();
  static final EntitlementService instance = EntitlementService._();

  /// Asks the server to check [purchase]. Throws if it can't be checked.
  Future<Entitlement> verifyPurchase(PurchaseDetails purchase) =>
      throw UnsupportedError('Purchase checks are not set up yet.');

  /// Live entitlement of the signed-in account.
  Stream<Entitlement> watch() => Stream.value(const Entitlement(isPro: false));
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'backend_service.dart';
import 'entitlement_service.dart';
import 'identity_service.dart';

/// Wraps the `in_app_purchase` plugin for the Pro subscription.
///
/// Buying never unlocks Pro by itself: every purchase goes to
/// [EntitlementService.verifyPurchase], and the app follows the server's
/// answer. A purchase is only marked complete once the server has checked it,
/// so one that couldn't be checked is tried again later.
///
/// Both products have to exist in App Store Connect and Play Console, see
/// `store/listing/pro-subscription.md`.
class BillingService {
  BillingService._();
  static final BillingService instance = BillingService._();

  static const monthlySku = 'padel_pro_monthly';
  static const annualSku = 'padel_pro_annual';

  late final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  final _resultsCtrl = StreamController<PurchaseResult>.broadcast();
  int _verifying = 0;

  /// Products and prices from the store, by product id.
  final products = <String, ProductDetails>{}.obs;

  /// Whether the store sells Pro. Until it does, the app doesn't offer Pro
  /// anywhere: App Review rejects an upgrade that can't be bought.
  bool get isProOnSale => products.isNotEmpty;

  /// Outcome of each purchase the store reports.
  Stream<PurchaseResult> get results => _resultsCtrl.stream;

  /// Listens for purchases from launch, so that ones finished outside the
  /// Pro screen (for example after an app restart) are handled too.
  Future<void> init() async {
    if (kIsWeb || _sub != null) return;
    _sub = _iap.purchaseStream.listen(
      _onPurchaseUpdated,
      onError: (e) => debugPrint('BillingService stream error: $e'),
    );
    await loadProducts();
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
    _resultsCtrl.close();
  }

  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      return await _iap.isAvailable();
    } catch (_) {
      return false;
    }
  }

  /// Fetches the Pro products. Returns false if the store has none.
  Future<bool> loadProducts() async {
    if (!await isAvailable()) return false;
    try {
      final response =
          await _iap.queryProductDetails({monthlySku, annualSku});
      final found = <String, ProductDetails>{};
      for (final p in response.productDetails) {
        // Google Play returns one entry per offer. Keep the full price.
        final known = found[p.id];
        if (known == null || p.rawPrice > known.rawPrice) found[p.id] = p;
      }
      products.assignAll(found);
    } catch (e) {
      debugPrint('BillingService product query error: $e');
    }
    return products.isNotEmpty;
  }

  /// Opens the store's payment sheet for [sku]. Returns true if it was
  /// requested; the outcome arrives on [results].
  Future<bool> buy(String sku) async {
    final product = products[sku];
    final uid = await IdentityService.instance.uid();
    if (product == null || uid == null) {
      _resultsCtrl.add(const PurchaseResult.error(
          'Pro is not available right now. Please try again later.'));
      return false;
    }
    try {
      return await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: _accountTokenFor(uid),
        ),
      );
    } on PlatformException catch (e) {
      // StoreKit 2 reports these two as exceptions, not on the stream.
      _resultsCtrl.add(switch (e.code) {
        'storekit2_purchase_cancelled' => const PurchaseResult.canceled(),
        'storekit2_purchase_pending' => const PurchaseResult.pending(),
        _ => PurchaseResult.error(e.message ?? 'Purchase failed.'),
      });
      return false;
    } catch (e) {
      debugPrint('BillingService buy error: $e');
      _resultsCtrl.add(const PurchaseResult.error(
          'The store could not start the payment. Please try again.'));
      return false;
    }
  }

  static final _uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false);

  /// Ties the purchase to the account. Apple only accepts UUIDs here.
  static String? _accountTokenFor(String uid) =>
      defaultTargetPlatform == TargetPlatform.android || _uuid.hasMatch(uid)
          ? uid
          : null;

  /// For players who already paid on another device or before a reinstall.
  /// Returns null if the store has no purchase for them.
  Future<PurchaseResult?> restorePurchases() async {
    if (!await isAvailable()) {
      return const PurchaseResult.error(
          'In-app purchases are not available on this device.');
    }
    PurchaseResult? result;
    final done = Completer<void>();
    final sub = results.listen((r) {
      result = r;
      if (!done.isCompleted) done.complete();
    });
    try {
      await _iap.restorePurchases();
      await done.future.timeout(const Duration(seconds: 3), onTimeout: () {});
      if (result == null && _verifying > 0) {
        await done.future
            .timeout(const Duration(seconds: 20), onTimeout: () {});
        result ??= const PurchaseResult.error(_notConfirmed);
      }
      return result;
    } catch (e) {
      debugPrint('BillingService restore error: $e');
      return const PurchaseResult.error(
          'Could not check your purchases. Please try again.');
    } finally {
      await sub.cancel();
    }
  }

  /// Quietly looks for purchases the server hasn't confirmed yet.
  Future<void> recheckPurchases() async {
    if (!await isAvailable()) return;
    try {
      await _iap.restorePurchases();
    } catch (e) {
      debugPrint('BillingService recheck error: $e');
    }
  }

  static const _notConfirmed =
      'We could not confirm your payment yet. You will not be charged twice. '
      'Tap Restore purchases in a few minutes.';

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != monthlySku && p.productID != annualSku) continue;
      switch (p.status) {
        case PurchaseStatus.pending:
          _resultsCtrl.add(const PurchaseResult.pending());
          continue;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          _verifying++;
          try {
            final e = await EntitlementService.instance.verifyPurchase(p);
            _resultsCtrl.add(e.isPro
                ? const PurchaseResult.success()
                : const PurchaseResult.error(
                    'This subscription is not active for this account.'));
          } catch (e) {
            // Not completed on purpose, so the store reports it again.
            debugPrint('BillingService verify error: $e');
            _resultsCtrl.add(PurchaseResult.error(
                e is BackendException && e.reason == 'other_account'
                    ? e.message
                    : _notConfirmed));
            continue;
          } finally {
            _verifying--;
          }
        case PurchaseStatus.error:
          _resultsCtrl
              .add(PurchaseResult.error(p.error?.message ?? 'Purchase failed.'));
        case PurchaseStatus.canceled:
          _resultsCtrl.add(const PurchaseResult.canceled());
      }
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
  }
}

/// Outcome of a purchase, for the UI.
class PurchaseResult {
  const PurchaseResult.success()
      : kind = PurchaseResultKind.success,
        message = null;
  const PurchaseResult.pending()
      : kind = PurchaseResultKind.pending,
        message = null;
  const PurchaseResult.canceled()
      : kind = PurchaseResultKind.canceled,
        message = null;
  const PurchaseResult.error(String msg)
      : kind = PurchaseResultKind.error,
        message = msg;

  final PurchaseResultKind kind;
  final String? message;
}

enum PurchaseResultKind { success, pending, canceled, error }

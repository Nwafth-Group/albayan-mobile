// ============================================
// FILE: lib/fatures/settings/data/datasource/google_play_purchase_service.dart
// ============================================
//
// Google Play subscriptions (Play Billing via `in_app_purchase`).
//
// Flow: Play charges the reader → the purchase token is sent to
// `POST /reader/subscriptions/purchase` → only after the backend accepts it
// is the purchase acknowledged ([InAppPurchase.completePurchase]). Play
// refunds purchases left unacknowledged for 3 days, so a purchase the
// backend didn't accept (offline, logged out, server error) is retried on
// the next launch ([init]) and on Restore Purchases.
//
// Play Console setup this expects: one subscription product per plan
// (`google_product_id`), each with one auto-renewing base plan; an optional
// free-trial offer on that base plan is used when the plan `has_trial`.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/constants.dart';
import '../../../../utils/shared_pref_helper.dart';
import '../models/subscription_model.dart';
import 'app_store_purchase_service.dart'
    show StorePurchaseException, StorePurchaseFailure;
import 'subscription_remote_data_source.dart';
import 'subscription_store.dart';

class GooglePlayPurchaseService implements SubscriptionStore {
  GooglePlayPurchaseService._();
  static final GooglePlayPurchaseService instance =
      GooglePlayPurchaseService._();

  /// Google Play subscriptions are only sold on Android.
  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// A Play Billing error as a [StorePurchaseException] whose reason picks a
  /// translated message — never Play's raw code (e.g.
  /// `BillingResponse.itemUnavailable`, which is what a build not installed
  /// from a Play testing track gets).
  static StorePurchaseException failureFromBillingError(IAPError? error) {
    final code = '${error?.message} ${error?.code}';
    if (code.contains('itemUnavailable')) {
      return const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }
    if (code.contains('userCanceled')) {
      return const StorePurchaseException(StorePurchaseFailure.cancelled);
    }
    if (code.contains('billingUnavailable') ||
        code.contains('serviceUnavailable') ||
        code.contains('serviceDisconnected') ||
        code.contains('featureNotSupported')) {
      return const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
    return const StorePurchaseException(StorePurchaseFailure.failed);
  }

  final InAppPurchase _iap = InAppPurchase.instance;
  final SubscriptionRemoteDataSource _api = SubscriptionRemoteDataSourceImpl(
    ApiService(),
  );

  StreamSubscription<List<PurchaseDetails>>? _subscription;

  /// product id → every offer Play returned for it (base plan + offers the
  /// reader is eligible for).
  final Map<String, List<GooglePlayProductDetails>> _offers = {};

  /// google_product_id → backend plan id, for purchases that arrive without
  /// a purchase in progress (launch retries, restores, pending payments).
  final Map<String, String> _planIdByProduct = {};

  _PendingBuy? _pendingBuy;
  List<UserSubscriptionModel>? _restored;
  Future<void> _inFlight = Future.value();

  @override
  String get platform => 'android';

  @override
  String? productIdOf(SubscriptionPlanModel plan) {
    final id = plan.googleProductId;
    return id == null || id.isEmpty ? null : id;
  }

  /// Starts listening to Play Billing and re-sends purchases the backend
  /// never acknowledged (Play doesn't re-deliver them on its own).
  @override
  void init() {
    if (!isSupported || _subscription != null) return;
    _subscription = _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('Play Billing stream error: $e'),
    );
    unawaited(_retryUnacknowledged());
  }

  void _registerPlans(Iterable<SubscriptionPlanModel> plans) {
    for (final p in plans) {
      final productId = productIdOf(p);
      if (productId != null) _planIdByProduct[productId] = p.id;
    }
  }

  /// The base-plan offer of each plan's product — its `price` is the
  /// recurring price Play shows the reader.
  @override
  Future<Map<String, ProductDetails>> loadProducts(
    Iterable<SubscriptionPlanModel> plans,
  ) async {
    if (!isSupported) return const {};
    _registerPlans(plans);
    final ids = {for (final p in plans) ?productIdOf(p)};
    final missing = ids.difference(_offers.keys.toSet());
    if (missing.isNotEmpty && await _iap.isAvailable()) {
      final response = await _iap.queryProductDetails(missing);
      if (response.error != null) {
        // e.g. BILLING_UNAVAILABLE: Play's own reason is in `details`.
        debugPrint(
          'Play products query failed: ${response.error!.code} '
          '${response.error!.message} ${response.error!.details}',
        );
      }
      if (response.notFoundIDs.isNotEmpty) {
        debugPrint('Play products not found: ${response.notFoundIDs}');
      }
      for (final d
          in response.productDetails.whereType<GooglePlayProductDetails>()) {
        (_offers[d.id] ??= []).add(d);
      }
    }
    return {
      for (final id in ids)
        if (_basePlan(id) != null) id: _basePlan(id)!,
    };
  }

  GooglePlayProductDetails? _basePlan(String productId) {
    final offers = _offers[productId];
    if (offers == null || offers.isEmpty) return null;
    for (final o in offers) {
      if (_offerDetails(o)?.offerId == null) return o;
    }
    return offers.first;
  }

  /// The offer to buy: the plan's free-trial offer when it has one and the
  /// reader is still eligible (Play only returns eligible offers),
  /// otherwise the base plan.
  GooglePlayProductDetails? _offerToBuy(SubscriptionPlanModel plan) {
    final productId = productIdOf(plan);
    if (productId == null) return null;
    final base = _basePlan(productId);
    if (!plan.hasTrial) return base;
    for (final o in _offers[productId] ?? const <GooglePlayProductDetails>[]) {
      final details = _offerDetails(o);
      if (details?.offerId != null &&
          (details?.pricingPhases.firstOrNull?.priceAmountMicros ?? 1) == 0) {
        return o;
      }
    }
    return base;
  }

  static SubscriptionOfferDetailsWrapper? _offerDetails(
    GooglePlayProductDetails d,
  ) {
    final i = d.subscriptionIndex;
    final all = d.productDetails.subscriptionOfferDetails;
    return i == null || all == null || i >= all.length ? null : all[i];
  }

  @override
  Future<UserSubscriptionModel> buy(
    SubscriptionPlanModel plan, {
    required String languageCode,
  }) async {
    final productId = productIdOf(plan);
    if (productId == null) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }
    if (!await _iap.isAvailable()) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
    await loadProducts([plan]);
    final offer = _offerToBuy(plan);
    if (offer == null) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }

    // Switching plans must replace the current Play subscription — a plain
    // purchase would run (and bill) both side by side.
    final current = await _activePlaySubscription(except: productId);

    _pendingBuy?.completer.completeError(
      const StorePurchaseException(StorePurchaseFailure.cancelled),
    );
    final pending = _PendingBuy(productId, languageCode);
    _pendingBuy = pending;

    try {
      final launched = await _iap.buyNonConsumable(
        purchaseParam: GooglePlayPurchaseParam(
          productDetails: offer,
          applicationUserName: _accountId,
          changeSubscriptionParam: current == null
              ? null
              : ChangeSubscriptionParam(
                  oldPurchaseDetails: current,
                  // Switch now; unused time of the old plan is credited.
                  replacementMode: ReplacementMode.withTimeProration,
                ),
        ),
      );
      if (!launched) {
        throw const StorePurchaseException(StorePurchaseFailure.failed);
      }
    } catch (e) {
      if (identical(_pendingBuy, pending)) _pendingBuy = null;
      throw e is StorePurchaseException
          ? e
          : StorePurchaseException(StorePurchaseFailure.failed, '$e');
    }
    return pending.completer.future;
  }

  /// The reader's other active Play subscription of this app, if any.
  Future<GooglePlayPurchaseDetails?> _activePlaySubscription({
    required String except,
  }) async {
    try {
      final response = await _iap
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .queryPastPurchases();
      for (final p in response.pastPurchases) {
        if (p.productID != except &&
            _planIdByProduct.containsKey(p.productID) &&
            p.billingClientPurchase.purchaseState ==
                PurchaseStateWrapper.purchased) {
          return p;
        }
      }
    } catch (e) {
      debugPrint('Play queryPastPurchases failed: $e');
    }
    return null;
  }

  @override
  Future<List<UserSubscriptionModel>> restore({
    required String languageCode,
  }) async {
    if (!isSupported || !await _iap.isAvailable()) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
    if (_planIdByProduct.isEmpty) {
      _registerPlans(await _api.getPlans(languageCode: languageCode));
    }
    final restored = _restored = <UserSubscriptionModel>[];
    try {
      // Play emits every owned purchase as one `restored` batch.
      await _iap.restorePurchases(applicationUserName: _accountId);
      await Future<void>.delayed(const Duration(seconds: 2));
      await _inFlight;
    } finally {
      _restored = null;
    }
    return restored;
  }

  @override
  Future<void> showManageSubscriptions({String? productId}) async {
    final url = Uri.https('play.google.com', '/store/account/subscriptions', {
      if (productId != null && productId.isNotEmpty) ...{
        'sku': productId,
        'package': GooglePlayConfig.packageName,
      },
    });
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
  }

  // ── Purchase handling ─────────────────────────────────────────

  /// Delivers purchases that were paid but never acknowledged (app killed
  /// before the backend answered, backend down, logged out, a pending
  /// payment that completed while the app was closed).
  Future<void> _retryUnacknowledged() async {
    if (!SharedPrefHelper.isLoggedIn()) return;
    try {
      if (!await _iap.isAvailable()) return;
      final response = await _iap
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .queryPastPurchases();
      final unacknowledged = response.pastPurchases
          .where(
            (p) =>
                !p.billingClientPurchase.isAcknowledged &&
                p.status == PurchaseStatus.purchased,
          )
          .toList();
      if (unacknowledged.isNotEmpty) _onPurchases(unacknowledged);
    } catch (e) {
      debugPrint('Play retry of unacknowledged purchases failed: $e');
    }
  }

  void _onPurchases(List<PurchaseDetails> purchases) {
    // Cart-order price tiers are handled by `GooglePlayOrderPaymentService`.
    final mine = purchases
        .where((p) => !StoreOrderConfig.isOrderProduct(p.productID))
        .toList();
    if (mine.isEmpty) return;
    // Handle batches one at a time so a restore can await all of them.
    _inFlight = _inFlight.then((_) async {
      for (final p in mine) {
        try {
          await _handle(p);
        } catch (e) {
          debugPrint('Play purchase handling failed for ${p.productID}: $e');
        }
      }
    });
  }

  Future<void> _handle(PurchaseDetails p) async {
    // A cancelled / failed billing flow arrives with an empty product id
    // (Play returns no purchase), so it belongs to the purchase in progress.
    final pending =
        (_pendingBuy?.productId == p.productID || p.productID.isEmpty)
        ? _pendingBuy
        : null;

    switch (p.status) {
      case PurchaseStatus.pending:
        // e.g. cash / bank payment — Play delivers it as `purchased` later.
        if (pending != null) {
          _pendingBuy = null;
          pending.completer.completeError(
            const StorePurchaseException(StorePurchaseFailure.pending),
          );
        }
        return;

      case PurchaseStatus.canceled:
      case PurchaseStatus.error:
        if (pending != null) {
          _pendingBuy = null;
          pending.completer.completeError(
            p.status == PurchaseStatus.canceled
                ? const StorePurchaseException(StorePurchaseFailure.cancelled)
                : failureFromBillingError(p.error),
          );
        }
        return;

      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        final languageCode = pending?.languageCode ?? lang;
        try {
          final sub = await _deliver(
            p,
            languageCode: languageCode,
            interactive: pending != null,
          );
          if (sub == null) {
            // A restored purchase with nothing active behind it.
            if (pending != null) {
              throw const StorePurchaseException(
                StorePurchaseFailure.serverRejected,
              );
            }
            return;
          }
          // Acknowledge only once the backend has the purchase.
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _restored?.add(sub);
          if (pending != null) {
            _pendingBuy = null;
            pending.completer.complete(sub);
          }
        } catch (e) {
          if (pending != null) {
            _pendingBuy = null;
            pending.completer.completeError(
              e is StorePurchaseException
                  ? e
                  : StorePurchaseException(
                      StorePurchaseFailure.serverRejected,
                      '$e',
                    ),
            );
          }
        }
    }
  }

  /// Sends a Play purchase token to the backend, which verifies it with the
  /// Google Play Developer API.
  Future<UserSubscriptionModel?> _deliver(
    PurchaseDetails p, {
    required String languageCode,
    required bool interactive,
  }) async {
    if (!SharedPrefHelper.isLoggedIn()) {
      throw const StorePurchaseException(StorePurchaseFailure.failed);
    }

    // Play order id (`GPA.1234-…`); renewals append `..0`, `..1`, ….
    final orderId = p.purchaseID;
    return syncStoreTransaction(
      _api,
      isRestore: p.status == PurchaseStatus.restored && !interactive,
      interactive: interactive,
      resolvePlanId: () async {
        if (_planIdByProduct[p.productID] == null) {
          _registerPlans(await _api.getPlans(languageCode: languageCode));
        }
        return _planIdByProduct[p.productID];
      },
      platform: platform,
      languageCode: languageCode,
      productId: p.productID,
      providerTransactionId: orderId,
      originalTransactionId: orderId?.split('..').first,
      // The purchase token identifies the subscription for the Play
      // Developer API (`purchases.subscriptionsv2.get`).
      receiptData: p.verificationData.serverVerificationData,
    );
  }

  /// The reader's id as Play's `obfuscatedAccountId`, so Real-time
  /// Developer Notifications can be matched to the account.
  static String? get _accountId {
    final id = SharedPrefHelper.getUser()?.id;
    return id == null || id.isEmpty || id.length > 64 ? null : id;
  }
}

class _PendingBuy {
  final String productId;
  final String languageCode;
  final Completer<UserSubscriptionModel> completer = Completer();
  _PendingBuy(this.productId, this.languageCode);
}

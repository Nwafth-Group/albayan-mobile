// ============================================
// FILE: lib/fatures/settings/data/datasource/app_store_purchase_service.dart
// ============================================
//
// Apple in-app subscriptions (StoreKit 2 via `in_app_purchase`).
//
// Flow: StoreKit charges the reader → the signed transaction (JWS) is sent
// to `POST /reader/subscriptions/purchase` → only after the backend accepts
// it is the transaction finished. A transaction the backend didn't accept
// (offline, logged out, server error) stays unfinished, and StoreKit
// re-delivers it on the next launch, where [_onPurchases] retries it.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/constants.dart';
import '../../../../utils/shared_pref_helper.dart';
import '../models/subscription_model.dart';
import 'subscription_remote_data_source.dart';
import 'subscription_store.dart';

/// Why a store purchase didn't produce a subscription.
enum StorePurchaseFailure {
  /// StoreKit isn't reachable (simulator without a StoreKit config,
  /// restricted device, no network).
  unavailable,

  /// The plan has no `apple_product_id`, or App Store Connect doesn't
  /// return that product (wrong id, missing agreements, not yet approved).
  productNotFound,

  /// The reader closed the payment sheet.
  cancelled,

  /// Waiting on Ask to Buy / SCA — it'll be delivered later.
  pending,

  /// StoreKit rejected it.
  failed,

  /// Apple charged the reader but the backend didn't activate it (its
  /// message was already shown by `ApiService`). The transaction is left
  /// unfinished and retried on the next launch or restore.
  serverRejected,
}

class StorePurchaseException implements Exception {
  final StorePurchaseFailure reason;
  final String? message;
  const StorePurchaseException(this.reason, [this.message]);

  @override
  String toString() => message ?? reason.name;
}

class AppStorePurchaseService implements SubscriptionStore {
  AppStorePurchaseService._();
  static final AppStorePurchaseService instance = AppStorePurchaseService._();

  /// Apple subscriptions are only sold on iOS.
  static bool get isSupported => !kIsWeb && Platform.isIOS;

  final InAppPurchase _iap = InAppPurchase.instance;
  final SubscriptionRemoteDataSource _api = SubscriptionRemoteDataSourceImpl(
    ApiService(),
  );

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  final Map<String, ProductDetails> _products = {};

  @override
  String get platform => 'ios';

  @override
  String? productIdOf(SubscriptionPlanModel plan) {
    final id = plan.appleProductId;
    return id == null || id.isEmpty ? null : id;
  }

  /// apple_product_id → backend plan id, for transactions that arrive
  /// without a purchase in progress (renewals, launches, restores).
  final Map<String, String> _planIdByProduct = {};

  _PendingBuy? _pendingBuy;
  List<UserSubscriptionModel>? _restored;

  /// Starts listening to StoreKit. Call once from `main()`, before
  /// `runApp`, so transactions left unfinished last session are delivered.
  @override
  void init() {
    if (!isSupported || _subscription != null) return;
    _subscription = _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('IAP stream error: $e'),
    );
  }

  /// Remembers which backend plan each Apple product belongs to.
  void registerPlans(Iterable<SubscriptionPlanModel> plans) {
    for (final p in plans) {
      final productId = p.appleProductId;
      if (productId != null && productId.isNotEmpty) {
        _planIdByProduct[productId] = p.id;
      }
    }
  }

  /// App Store products (localized price, period) for [plans] that have an
  /// `apple_product_id`, keyed by that id. Missing ids are simply absent.
  @override
  Future<Map<String, ProductDetails>> loadProducts(
    Iterable<SubscriptionPlanModel> plans,
  ) async {
    if (!isSupported) return const {};
    registerPlans(plans);
    final ids = {
      for (final p in plans)
        if (p.appleProductId?.isNotEmpty ?? false) p.appleProductId!,
    };
    final missing = ids.difference(_products.keys.toSet());
    if (missing.isNotEmpty && await _iap.isAvailable()) {
      final response = await _iap.queryProductDetails(missing);
      if (response.notFoundIDs.isNotEmpty) {
        debugPrint('IAP products not found: ${response.notFoundIDs}');
      }
      for (final d in response.productDetails) {
        _products[d.id] = d;
      }
    }
    return {
      for (final id in ids)
        if (_products[id] != null) id: _products[id]!,
    };
  }

  /// Opens Apple's payment sheet for [plan] and completes once the backend
  /// has activated the subscription.
  ///
  /// Throws [StorePurchaseException] when it doesn't go through.
  @override
  Future<UserSubscriptionModel> buy(
    SubscriptionPlanModel plan, {
    required String languageCode,
  }) async {
    final productId = plan.appleProductId;
    if (productId == null || productId.isEmpty) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }
    if (!await _iap.isAvailable()) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
    final product = (await loadProducts([plan]))[productId];
    if (product == null) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }

    _pendingBuy?.completer.completeError(
      const StorePurchaseException(StorePurchaseFailure.cancelled),
    );
    final pending = _PendingBuy(productId, languageCode);
    _pendingBuy = pending;

    try {
      await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: _appAccountToken,
        ),
      );
    } catch (e) {
      if (identical(_pendingBuy, pending)) _pendingBuy = null;
      throw StorePurchaseException(StorePurchaseFailure.failed, '$e');
    }
    return pending.completer.future;
  }

  /// Re-sends the reader's active App Store subscriptions to the backend
  /// (e.g. a new device or a reinstall). Returns what the backend activated.
  @override
  Future<List<UserSubscriptionModel>> restore({
    required String languageCode,
  }) async {
    if (!isSupported || !await _iap.isAvailable()) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
    if (_planIdByProduct.isEmpty) {
      registerPlans(await _api.getPlans(languageCode: languageCode));
    }
    final restored = _restored = <UserSubscriptionModel>[];
    try {
      // StoreKit 2 emits every current entitlement as one `restored` batch
      // before this returns; give the stream a moment to deliver it.
      await _iap.restorePurchases(applicationUserName: _appAccountToken);
      await Future<void>.delayed(const Duration(seconds: 2));
      await _inFlight;
    } finally {
      _restored = null;
    }
    return restored;
  }

  /// Opens Apple's own "manage subscription" sheet (cancel / change plan).
  @override
  Future<void> showManageSubscriptions({String? productId}) async {
    if (!isSupported) return;
    await _iap
        .getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>()
        .showManageSubscriptions();
  }

  // ── Transaction handling ──────────────────────────────────────

  Future<void> _inFlight = Future.value();

  void _onPurchases(List<PurchaseDetails> purchases) {
    // Cart-order price tiers are handled by `AppStoreOrderPaymentService`.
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
          debugPrint('IAP handling failed for ${p.productID}: $e');
        }
      }
    });
  }

  Future<void> _handle(PurchaseDetails p) async {
    final pending = _pendingBuy?.productId == p.productID ? _pendingBuy : null;

    switch (p.status) {
      case PurchaseStatus.pending:
        if (pending != null) {
          _pendingBuy = null;
          pending.completer.completeError(
            const StorePurchaseException(StorePurchaseFailure.pending),
          );
        }
        return;

      case PurchaseStatus.canceled:
      case PurchaseStatus.error:
        if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        if (pending != null) {
          _pendingBuy = null;
          pending.completer.completeError(
            p.status == PurchaseStatus.canceled
                ? const StorePurchaseException(StorePurchaseFailure.cancelled)
                : StorePurchaseException(
                    StorePurchaseFailure.failed,
                    p.error?.message,
                  ),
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
            // A restored transaction with nothing active behind it.
            if (pending != null) {
              throw const StorePurchaseException(
                StorePurchaseFailure.serverRejected,
              );
            }
            return;
          }
          // Finish only once the backend has the transaction. The backend
          // already activated it, so a failed finish (e.g. a local Xcode
          // StoreKit transaction with id 0) doesn't fail the purchase.
          try {
            await _iap.completePurchase(p);
          } catch (e) {
            debugPrint('IAP finish failed for ${p.productID}: $e');
          }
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

  /// Sends a verified App Store transaction to the backend, which looks it
  /// up with the App Store Server API (`provider_transaction_id`).
  Future<UserSubscriptionModel?> _deliver(
    PurchaseDetails p, {
    required String languageCode,
    required bool interactive,
  }) async {
    // Purchases are tied to a reader account; leave the transaction
    // unfinished until someone is logged in.
    if (!SharedPrefHelper.isLoggedIn()) {
      throw const StorePurchaseException(StorePurchaseFailure.failed);
    }

    final sk2 = p is SK2PurchaseDetails ? p.sk2Transaction : null;
    return syncStoreTransaction(
      _api,
      isRestore: p.status == PurchaseStatus.restored && !interactive,
      interactive: interactive,
      resolvePlanId: () async {
        if (_planIdByProduct[p.productID] == null) {
          registerPlans(await _api.getPlans(languageCode: languageCode));
        }
        return _planIdByProduct[p.productID];
      },
      platform: platform,
      languageCode: languageCode,
      productId: p.productID,
      // StoreKit 2 transaction id — what the backend verifies with Apple.
      providerTransactionId: p.purchaseID,
      originalTransactionId: sk2?.originalId,
      // StoreKit 2: the JWS-signed transaction, verifiable with Apple's
      // App Store Server Library / public certificates.
      receiptData: p.verificationData.serverVerificationData,
    );
  }

  /// The reader's id as StoreKit's `appAccountToken`, so App Store Server
  /// Notifications can be matched to the account. Only UUIDs are accepted.
  static String? get _appAccountToken {
    final id = SharedPrefHelper.getUser()?.id;
    if (id == null) return null;
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    return uuid.hasMatch(id) ? id : null;
  }
}

class _PendingBuy {
  final String productId;
  final String languageCode;
  final Completer<UserSubscriptionModel> completer = Completer();
  _PendingBuy(this.productId, this.languageCode);
}

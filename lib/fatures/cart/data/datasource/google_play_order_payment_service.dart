// ============================================
// FILE: lib/fatures/cart/data/datasource/google_play_order_payment_service.dart
// ============================================
//
// Pays cart orders (books, articles, issues, packages — gifts included)
// through Google Play Billing on Android (Play's Payments policy).
//
// Same model as the App Store side: every order is paid with one
// *consumable* one-time "price tier" product (`albayan.order.*`) that the
// backend picks for the order total:
//
//   1. `POST /reader/cart/checkout {payment_method: google_play_iap}` → a
//      pending order carrying its `google_product_id`.
//   2. Play charges the reader for that tier, with the order id as the
//      purchase's `obfuscatedAccountId`.
//   3. The purchase token goes to `POST /reader/payments/google/verify`,
//      which checks it with the Play Developer API, marks the order paid
//      and delivers its content.
//   4. Only then is the purchase consumed (so the tier can be bought
//      again). Play refunds purchases that aren't consumed/acknowledged
//      within 3 days, and doesn't re-deliver them on its own — so ones the
//      backend didn't accept are re-sent on launch, before every new
//      payment, and on Restore Purchases ([retryUnfinished]).

import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/app_navigator.dart';
import '../../../../utils/constants.dart';
import '../../../../utils/shared_pref_helper.dart';
import '../../../settings/data/datasource/app_store_purchase_service.dart'
    show StorePurchaseException, StorePurchaseFailure;
import '../../../settings/data/datasource/google_play_purchase_service.dart'
    show GooglePlayPurchaseService;
import '../models/cart_model.dart';
import '../models/cart_payment_method.dart';
import '../models/checkout_order_model.dart';
import 'cart_remote_data_source.dart';
import 'order_payment_store.dart';

class GooglePlayOrderPaymentService implements OrderPaymentStore {
  GooglePlayOrderPaymentService._();
  static final GooglePlayOrderPaymentService instance =
      GooglePlayOrderPaymentService._();

  /// Orders are paid through Google Play only on Android.
  static bool get isSupported => GooglePlayPurchaseService.isSupported;

  final InAppPurchase _iap = InAppPurchase.instance;
  final CartRemoteDataSource _api = CartRemoteDataSourceImpl(ApiService());

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  final Map<String, ProductDetails> _products = {};
  _PendingPayment? _pending;
  Future<void> _inFlight = Future.value();

  /// purchase token → its delivery in progress, so the same purchase
  /// arriving twice (stream + retry) is only sent and consumed once.
  final Map<String, Future<CheckoutOrderModel>> _deliveries = {};

  InAppPurchaseAndroidPlatformAddition get _android =>
      _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();

  @override
  CartPaymentMethod get paymentMethod => CartPaymentMethod.googlePlayIap;

  @override
  String? productIdOf(CartSummaryModel summary) => summary.googleProductId;

  /// Starts listening to Play Billing and re-sends order payments the
  /// backend never confirmed. Call once from `main()`, before `runApp`.
  @override
  void init() {
    if (!isSupported || _subscription != null) return;
    _subscription = _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('Play Billing (orders) error: $e'),
    );
    unawaited(_retryOnLaunch());
  }

  Future<void> _retryOnLaunch() async {
    final paid = await retryUnfinished();
    if (paid.isNotEmpty) {
      AppNavigator.showSuccessSnackBar(AppStrings.orderPaymentRecovered.tr());
    }
  }

  /// The Play product for a price tier — its `price` is Play's localized
  /// price, which is what the reader is actually charged.
  @override
  Future<ProductDetails?> loadProduct(String productId) async {
    if (!isSupported) return null;
    final cached = _products[productId];
    if (cached != null) return cached;
    if (!await _iap.isAvailable()) return null;
    final response = await _iap.queryProductDetails({productId});
    if (response.notFoundIDs.isNotEmpty) {
      debugPrint('Play products not found: ${response.notFoundIDs}');
    }
    for (final d in response.productDetails) {
      _products[d.id] ??= d;
    }
    return _products[productId];
  }

  /// Opens Play's payment sheet for the pending `google_play_iap` [order]
  /// and completes with the paid order once the backend has verified it.
  ///
  /// Throws [StorePurchaseException] when it doesn't go through.
  @override
  Future<CheckoutOrderModel> pay(CheckoutOrderModel order) async {
    final productId = order.googleProductId;
    if (productId == null ||
        !StoreOrderConfig.isOrderProduct(productId) ||
        order.id.isEmpty ||
        order.id.length > 64) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }
    if (!await _iap.isAvailable()) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
    // An unconsumed purchase of the same tier (charged, never confirmed)
    // would block buying it again — settle those first.
    await retryUnfinished();

    final product = await loadProduct(productId);
    if (product == null) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }

    _pending?.completer.completeError(
      const StorePurchaseException(StorePurchaseFailure.cancelled),
    );
    final pending = _PendingPayment(productId, order.id);
    _pending = pending;
    await SharedPrefHelper.savePendingStoreOrder(productId, order.id);

    try {
      final launched = await _iap.buyConsumable(
        purchaseParam: GooglePlayPurchaseParam(
          productDetails: product,
          // Play's obfuscatedAccountId (≤ 64 chars) — ties the purchase to
          // the order; the backend reads it back from the Play API.
          applicationUserName: order.id,
        ),
        // Consumed only after the backend has verified it (see [_deliver]).
        autoConsume: false,
      );
      if (!launched) {
        throw const StorePurchaseException(StorePurchaseFailure.failed);
      }
    } catch (e) {
      if (identical(_pending, pending)) _pending = null;
      throw e is StorePurchaseException
          ? e
          : StorePurchaseException(StorePurchaseFailure.failed, '$e');
    }
    return pending.completer.future;
  }

  /// Re-sends paid order purchases Play still holds unconsumed (app killed
  /// before the backend answered, backend down, logged out, or a pending
  /// cash / bank payment that completed while the app was closed).
  @override
  Future<List<CheckoutOrderModel>> retryUnfinished() async {
    if (!isSupported || !SharedPrefHelper.isLoggedIn()) return const [];
    final List<GooglePlayPurchaseDetails> owned;
    try {
      if (!await _iap.isAvailable()) return const [];
      final response = await _android.queryPastPurchases();
      owned = response.pastPurchases
          .where(
            (p) =>
                StoreOrderConfig.isOrderProduct(p.productID) &&
                p.billingClientPurchase.purchaseState ==
                    PurchaseStateWrapper.purchased,
          )
          .toList();
    } catch (e) {
      debugPrint('Play queryPastPurchases (orders) failed: $e');
      return const [];
    }
    final paid = <CheckoutOrderModel>[];
    for (final p in owned) {
      try {
        paid.add(await _deliver(p));
      } catch (e) {
        debugPrint('Play order retry failed for ${p.purchaseID}: $e');
      }
    }
    return paid;
  }

  // ── Purchase handling ─────────────────────────────────────────

  void _onPurchases(List<PurchaseDetails> purchases) {
    // A cancelled / failed billing flow arrives with an empty product id;
    // it only matters if an order payment is in progress.
    final mine = purchases
        .where(
          (p) =>
              StoreOrderConfig.isOrderProduct(p.productID) ||
              (p.productID.isEmpty && _pending != null),
        )
        .toList();
    if (mine.isEmpty) return;
    _inFlight = _inFlight.then((_) async {
      for (final p in mine) {
        try {
          await _handle(p);
        } catch (e) {
          debugPrint('Play order handling failed for ${p.productID}: $e');
        }
      }
    });
  }

  Future<void> _handle(PurchaseDetails p) async {
    final accountId = p is GooglePlayPurchaseDetails
        ? p.billingClientPurchase.obfuscatedAccountId
        : null;
    final candidate =
        (_pending != null &&
            (p.productID.isEmpty || _pending!.productId == p.productID))
        ? _pending
        : null;
    // A purchase carrying another order's id is a left-over one, not the
    // payment in progress.
    final pending =
        (candidate != null &&
            (accountId == null ||
                accountId.isEmpty ||
                accountId == candidate.orderId))
        ? candidate
        : null;

    void fail(StorePurchaseException e) {
      if (pending == null) return;
      if (identical(_pending, pending)) _pending = null;
      pending.completer.completeError(e);
    }

    switch (p.status) {
      case PurchaseStatus.pending:
        // Cash / bank payment: Play delivers it as `purchased` once paid.
        fail(const StorePurchaseException(StorePurchaseFailure.pending));
        return;

      case PurchaseStatus.canceled:
      case PurchaseStatus.error:
        if (pending != null) {
          await SharedPrefHelper.clearPendingStoreOrder(pending.productId);
        }
        final alreadyOwned =
            p.error?.message.contains('itemAlreadyOwned') ?? false;
        fail(
          p.status == PurchaseStatus.canceled
              ? const StorePurchaseException(StorePurchaseFailure.cancelled)
              : StorePurchaseException(
                  StorePurchaseFailure.failed,
                  alreadyOwned
                      ? AppStrings.playOrderAlreadyOwned.tr()
                      : p.error?.details?.toString() ?? p.error?.message,
                ),
        );
        return;

      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        if (p is! GooglePlayPurchaseDetails ||
            p.billingClientPurchase.purchaseState !=
                PurchaseStateWrapper.purchased) {
          return;
        }
        // Orders belong to a reader account; leave the purchase unconsumed
        // until someone is logged in.
        if (!SharedPrefHelper.isLoggedIn()) {
          fail(const StorePurchaseException(StorePurchaseFailure.failed));
          return;
        }
        final CheckoutOrderModel order;
        try {
          order = await _deliver(p, pendingOrderId: pending?.orderId);
        } catch (e) {
          // Charged but not confirmed — stays unconsumed and is retried.
          fail(
            StorePurchaseException(StorePurchaseFailure.serverRejected, '$e'),
          );
          return;
        }
        if (pending != null) {
          if (identical(_pending, pending)) _pending = null;
          pending.completer.complete(order);
        } else if (p.status == PurchaseStatus.purchased) {
          // A payment from earlier (e.g. a pending one) just went through.
          AppNavigator.showSuccessSnackBar(
            AppStrings.orderPaymentRecovered.tr(),
          );
        }
    }
  }

  /// Sends a paid Play purchase to the backend, then consumes it. Calls for
  /// a purchase already being delivered share that delivery.
  Future<CheckoutOrderModel> _deliver(
    GooglePlayPurchaseDetails p, {
    String? pendingOrderId,
  }) {
    final token = p.verificationData.serverVerificationData;
    return _deliveries[token] ??= _doDeliver(
      p,
      pendingOrderId,
    ).whenComplete(() => _deliveries.remove(token));
  }

  Future<CheckoutOrderModel> _doDeliver(
    GooglePlayPurchaseDetails p,
    String? pendingOrderId,
  ) async {
    final accountId = p.billingClientPurchase.obfuscatedAccountId;
    final playOrderId = p.purchaseID;
    final order = await _api.verifyGooglePayment(
      // The order id signed into the purchase, else the payment in
      // progress, else the one saved before the payment sheet opened.
      orderId: (accountId != null && accountId.isNotEmpty)
          ? accountId
          : pendingOrderId ??
                SharedPrefHelper.getPendingStoreOrder(p.productID),
      productId: p.productID,
      // Play order id (`GPA.1234-…`).
      playOrderId: (playOrderId == null || playOrderId.isEmpty)
          ? null
          : playOrderId,
      // Verified by the backend with `purchases.products.get`.
      purchaseToken: p.verificationData.serverVerificationData,
    );
    // Consume only once the backend has the purchase. If this fails the
    // backend's own server-side consume (or the next retry) covers it.
    try {
      final result = await _android.consumePurchase(p);
      if (result.responseCode != BillingResponse.ok) {
        debugPrint('Play consume failed: ${result.responseCode}');
      }
    } catch (e) {
      debugPrint('Play consume failed: $e');
    }
    await SharedPrefHelper.clearPendingStoreOrder(p.productID);
    return order;
  }
}

class _PendingPayment {
  final String productId;
  final String orderId;
  final Completer<CheckoutOrderModel> completer = Completer();
  _PendingPayment(this.productId, this.orderId);
}

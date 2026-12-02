// ============================================
// FILE: lib/fatures/cart/data/datasource/app_store_order_payment_service.dart
// ============================================
//
// Pays cart orders (books, articles, issues, packages — gifts included)
// through App Store in-app purchases on iOS (App Review guideline 3.1.1).
//
// Apple can't charge an arbitrary cart total, so every order is paid with
// one *consumable* "price tier" product (`albayan.order.*`) that the backend
// picks for the order total:
//
//   1. `POST /reader/cart/checkout {payment_method: apple_iap}` → a pending
//      order carrying its `apple_product_id`.
//   2. StoreKit charges the reader for that tier, with the order id as the
//      transaction's appAccountToken (when it's a UUID).
//   3. The signed transaction (JWS) goes to `POST /reader/payments/apple/
//      verify`, which marks the order paid and delivers its content.
//   4. Only then is the transaction finished. One the backend didn't accept
//      (offline, logged out, server error) stays unfinished and is retried
//      on the next launch — or right away via [retryUnfinished].

import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/app_navigator.dart';
import '../../../../utils/constants.dart';
import '../../../../utils/shared_pref_helper.dart';
import '../../../settings/data/datasource/app_store_purchase_service.dart'
    show AppStorePurchaseService, StorePurchaseException, StorePurchaseFailure;
import '../models/cart_model.dart';
import '../models/cart_payment_method.dart';
import '../models/checkout_order_model.dart';
import 'cart_remote_data_source.dart';
import 'order_payment_store.dart';

class AppStoreOrderPaymentService implements OrderPaymentStore {
  AppStoreOrderPaymentService._();
  static final AppStoreOrderPaymentService instance =
      AppStoreOrderPaymentService._();

  /// Orders are paid through the App Store only on iOS.
  static bool get isSupported => AppStorePurchaseService.isSupported;

  final InAppPurchase _iap = InAppPurchase.instance;
  final CartRemoteDataSource _api = CartRemoteDataSourceImpl(ApiService());

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  final Map<String, ProductDetails> _products = {};
  _PendingPayment? _pending;
  Future<void> _inFlight = Future.value();

  @override
  CartPaymentMethod get paymentMethod => CartPaymentMethod.appleIap;

  @override
  String? productIdOf(CartSummaryModel summary) => summary.appleProductId;

  /// Starts listening to StoreKit. Call once from `main()`, before
  /// `runApp`, so order payments left unfinished last session are
  /// delivered (and retried) on launch.
  @override
  void init() {
    if (!isSupported || _subscription != null) return;
    _subscription = _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('IAP (orders) stream error: $e'),
    );
  }

  /// The App Store product for a price tier — its `price` is Apple's
  /// localized price, which is what the reader is actually charged.
  @override
  Future<ProductDetails?> loadProduct(String productId) async {
    if (!isSupported) return null;
    final cached = _products[productId];
    if (cached != null) return cached;
    if (!await _iap.isAvailable()) return null;
    final response = await _iap.queryProductDetails({productId});
    if (response.notFoundIDs.isNotEmpty) {
      debugPrint('IAP products not found: ${response.notFoundIDs}');
    }
    for (final d in response.productDetails) {
      _products[d.id] = d;
    }
    return _products[productId];
  }

  /// Opens Apple's payment sheet for the pending `apple_iap` [order] and
  /// completes with the paid order once the backend has verified it.
  ///
  /// Throws [StorePurchaseException] when it doesn't go through.
  @override
  Future<CheckoutOrderModel> pay(CheckoutOrderModel order) async {
    final productId = order.appleProductId;
    if (productId == null ||
        !StoreOrderConfig.isOrderProduct(productId) ||
        order.id.isEmpty) {
      throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
    }
    if (!await _iap.isAvailable()) {
      throw const StorePurchaseException(StorePurchaseFailure.unavailable);
    }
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
    _log('pay: order=${order.id} product=$productId '
        'token=${_uuidOrNull(order.id)}');

    try {
      await _iap.buyConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: _uuidOrNull(order.id),
        ),
      );
    } catch (e) {
      _log('buyConsumable threw: $e');
      if (identical(_pending, pending)) _pending = null;
      throw StorePurchaseException(StorePurchaseFailure.failed, '$e');
    }
    _log('payment sheet closed; waiting for the transaction');
    return pending.completer.future;
  }

  /// Re-sends App Store order payments that were charged but never
  /// confirmed by the backend (e.g. it was unreachable), without waiting
  /// for the next launch. Returns the orders the backend now accepted.
  @override
  Future<List<CheckoutOrderModel>> retryUnfinished() async {
    if (!isSupported || !SharedPrefHelper.isLoggedIn()) return const [];
    final List<SK2Transaction> unfinished;
    try {
      unfinished = await SK2Transaction.unfinishedTransactions();
    } catch (_) {
      return const [];
    }
    final paid = <CheckoutOrderModel>[];
    for (final t in unfinished) {
      final jws = t.receiptData;
      if (!StoreOrderConfig.isOrderProduct(t.productId) || jws == null) {
        continue;
      }
      try {
        final order = await _api.verifyApplePayment(
          orderId: _orderIdFor(t.productId, t.appAccountToken, null),
          productId: t.productId,
          transactionId: t.id,
          originalTransactionId: t.originalId,
          receiptData: jws,
        );
        await SK2Transaction.finish(int.parse(t.id));
        await SharedPrefHelper.clearPendingStoreOrder(t.productId);
        paid.add(order);
      } catch (e) {
        debugPrint('IAP order retry failed for ${t.id}: $e');
      }
    }
    return paid;
  }

  // ── Transaction handling ──────────────────────────────────────

  void _onPurchases(List<PurchaseDetails> purchases) {
    for (final p in purchases) {
      _log('stream: product=${p.productID} status=${p.status.name} '
          'id=${p.purchaseID} '
          'token=${p is SK2PurchaseDetails ? p.appAccountToken : null} '
          'error=${p.error?.message}');
    }
    final mine = purchases
        .where((p) => StoreOrderConfig.isOrderProduct(p.productID))
        .toList();
    if (mine.isEmpty) return;
    _inFlight = _inFlight.then((_) async {
      for (final p in mine) {
        try {
          await _handle(p);
        } catch (e) {
          debugPrint('IAP order handling failed for ${p.productID}: $e');
        }
      }
    });
  }

  Future<void> _handle(PurchaseDetails p) async {
    final token = p is SK2PurchaseDetails ? p.appAccountToken : null;
    final candidate = _pending?.productId == p.productID ? _pending : null;
    // A transaction carrying another order's token is a left-over one being
    // re-delivered, not the payment in progress.
    final pending =
        (candidate != null &&
            (token == null ||
                token.toLowerCase() == candidate.orderId.toLowerCase()))
        ? candidate
        : null;

    _log('handle: in-progress=${_pending?.orderId} '
        'matched=${pending != null}');

    void fail(StorePurchaseException e) {
      _log('failed: ${e.reason.name} ${e.message ?? ''}');
      if (pending == null) return;
      if (identical(_pending, pending)) _pending = null;
      pending.completer.completeError(e);
    }

    switch (p.status) {
      case PurchaseStatus.pending:
        fail(const StorePurchaseException(StorePurchaseFailure.pending));
        return;

      case PurchaseStatus.canceled:
      case PurchaseStatus.error:
        if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        if (pending != null) {
          await SharedPrefHelper.clearPendingStoreOrder(p.productID);
        }
        fail(
          p.status == PurchaseStatus.canceled
              ? const StorePurchaseException(StorePurchaseFailure.cancelled)
              : StorePurchaseException(
                  StorePurchaseFailure.failed,
                  p.error?.message,
                ),
        );
        return;

      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        // Orders belong to a reader account; leave the transaction
        // unfinished until someone is logged in.
        if (!SharedPrefHelper.isLoggedIn()) {
          fail(const StorePurchaseException(StorePurchaseFailure.failed));
          return;
        }
        final CheckoutOrderModel order;
        try {
          final sk2 = p is SK2PurchaseDetails ? p.sk2Transaction : null;
          _log('verify: sending transaction ${p.purchaseID}');
          order = await _api.verifyApplePayment(
            orderId: _orderIdFor(p.productID, token, pending?.orderId),
            productId: p.productID,
            transactionId: p.purchaseID,
            originalTransactionId: sk2?.originalId,
            // StoreKit 2: the JWS-signed transaction, verifiable with
            // Apple's App Store Server Library / public certificates.
            receiptData: p.verificationData.serverVerificationData,
          );
        } catch (e) {
          // Charged but not confirmed — stays unfinished and is retried.
          fail(
            StorePurchaseException(StorePurchaseFailure.serverRejected, '$e'),
          );
          return;
        }
        _log('verify: ok order=${order.id} '
            'payment_status=${order.paymentStatus}');
        // Finish only once the backend has the transaction; the order is
        // already paid, so a failed finish doesn't fail the payment.
        try {
          await _iap.completePurchase(p);
        } catch (e) {
          debugPrint('IAP order finish failed for ${p.productID}: $e');
        }
        await SharedPrefHelper.clearPendingStoreOrder(p.productID);
        if (pending != null) {
          if (identical(_pending, pending)) _pending = null;
          pending.completer.complete(order);
        } else {
          // A payment from an earlier session just went through.
          AppNavigator.showSuccessSnackBar(
            AppStrings.orderPaymentRecovered.tr(),
          );
        }
    }
  }

  /// The order a transaction paid: the appAccountToken StoreKit signed
  /// into it, else the payment in progress, else the one saved before the
  /// payment sheet opened.
  static String? _orderIdFor(
    String productId,
    String? appAccountToken,
    String? pendingOrderId,
  ) {
    if (appAccountToken != null && appAccountToken.isNotEmpty) {
      return appAccountToken;
    }
    return pendingOrderId ?? SharedPrefHelper.getPendingStoreOrder(productId);
  }

  /// Purchase-flow trace, shown in the Xcode / flutter console in debug
  /// builds only.
  static void _log(String message) {
    if (kDebugMode) debugPrint('IAP order $message');
  }

  /// StoreKit only accepts a UUID as appAccountToken.
  static String? _uuidOrNull(String id) {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    return uuid.hasMatch(id) ? id : null;
  }
}

class _PendingPayment {
  final String productId;
  final String orderId;
  final Completer<CheckoutOrderModel> completer = Completer();
  _PendingPayment(this.productId, this.orderId);
}

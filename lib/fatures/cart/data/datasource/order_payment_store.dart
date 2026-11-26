// ============================================
// FILE: lib/fatures/cart/data/datasource/order_payment_store.dart
// ============================================
//
// The platform's store for paying cart orders — App Store on iOS, Google
// Play on Android — behind one interface, so the checkout screen doesn't
// care which one it's talking to (mirrors `SubscriptionStore`).

import 'package:in_app_purchase/in_app_purchase.dart';

import '../models/cart_model.dart';
import '../models/cart_payment_method.dart';
import '../models/checkout_order_model.dart';
import 'app_store_order_payment_service.dart';
import 'google_play_order_payment_service.dart';

abstract class OrderPaymentStore {
  /// The store orders are paid through on this device, or null (web /
  /// desktop), where checkout goes through the backend directly.
  static OrderPaymentStore? get current {
    if (AppStoreOrderPaymentService.isSupported) {
      return AppStoreOrderPaymentService.instance;
    }
    if (GooglePlayOrderPaymentService.isSupported) {
      return GooglePlayOrderPaymentService.instance;
    }
    return null;
  }

  /// The `payment_method` checkout is called with (`apple_iap` /
  /// `google_play_iap`) — it creates a pending order.
  CartPaymentMethod get paymentMethod;

  /// The price tier for a cart summary or order total in this store
  /// (`apple_product_id` / `google_product_id`), or null.
  String? productIdOf(CartSummaryModel summary);

  /// Starts listening for store purchases; call once before `runApp`.
  void init();

  /// The store product for a price tier — its `price` is the localized
  /// price the reader is actually charged.
  Future<ProductDetails?> loadProduct(String productId);

  /// Charges the reader for the pending [order] and completes with the
  /// paid order once the backend has verified it. Throws
  /// `StorePurchaseException`.
  Future<CheckoutOrderModel> pay(CheckoutOrderModel order);

  /// Re-sends order payments the store charged but the backend never
  /// confirmed. Returns the orders the backend now accepted.
  Future<List<CheckoutOrderModel>> retryUnfinished();
}

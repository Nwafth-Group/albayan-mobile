// ============================================
// FILE: lib/fatures/cart/data/datasource/cart_remote_data_source.dart
// ============================================

import 'package:albayan/utils/api_client.dart';
import 'package:albayan/utils/constants.dart';

import '../models/cart_model.dart';
import '../models/cart_payment_method.dart';
import '../models/checkout_order_model.dart';
import '../../../library/utils/library_events.dart';
import '../../utils/cart_events.dart';

abstract class CartRemoteDataSource {
  /// GET /reader/cart
  Future<CartModel> getCart();

  /// POST /reader/cart/items
  /// body: { "type": "book|package|article|issue", "id": "...", "is_gift": bool }
  Future<void> addItem({
    required String type,
    required String id,
    bool isGift = false,
  });

  /// PATCH /reader/cart/items/{cartItemId}/gift  body: { "is_gift": bool }
  Future<void> setItemGift(String cartItemId, bool isGift);

  /// Sets every item in [cart] (fetched when omitted) to [isGift], patching
  /// only the items that differ.
  Future<void> setAllItemsGift(bool isGift, {CartModel? cart});

  /// DELETE /reader/cart/items/{cartItemId}
  Future<void> removeItem(String cartItemId);

  /// POST /reader/cart/apply-coupon
  /// body: { "code": "..." }
  Future<void> applyCoupon(String code);

  /// POST /reader/cart/remove-coupon
  Future<void> removeCoupon();

  /// POST /reader/cart/checkout
  /// body: { "payment_method": "apple_pay|google_pay|credit_card|mada|simulated_payment" }
  /// Returns the created order (with its invoice).
  Future<CheckoutOrderModel> checkout(CartPaymentMethod paymentMethod);

  /// POST /reader/payments/apple/verify
  /// body: { "order_id", "platform": "ios", "transaction_id",
  ///         "original_transaction_id", "product_id",
  ///         "signed_transaction_info" / "receipt_data" (JWS) }
  /// response: { "data": { "already_verified", "order": {...} } }
  /// Sends the App Store transaction (StoreKit 2 JWS) that paid a pending
  /// `apple_iap` order. Returns the order, now paid.
  Future<CheckoutOrderModel> verifyApplePayment({
    required String? orderId,
    required String productId,
    required String? transactionId,
    required String? originalTransactionId,
    required String receiptData,
  });

  /// POST /reader/payments/google/verify
  /// body: { "order_id", "platform": "android", "product_id",
  ///         "transaction_id" (GPA…), "purchase_token" / "receipt_data" }
  /// response: { "data": { "already_verified", "order": {...} } }
  /// Sends the Play purchase (its purchase token) that paid a pending
  /// `google_play_iap` order. Returns the order, now paid.
  Future<CheckoutOrderModel> verifyGooglePayment({
    required String? orderId,
    required String productId,
    required String? playOrderId,
    required String purchaseToken,
  });
}

class CartRemoteDataSourceImpl implements CartRemoteDataSource {
  final ApiService _api;

  CartRemoteDataSourceImpl(this._api);

  @override
  Future<CartModel> getCart() async {
    final response = await _api.get(ApiConstants.cart);
    final data = response['data'];
    final cart = data is Map<String, dynamic>
        ? CartModel.fromJson(data)
        : CartModel.empty;
    CartEvents.publish(cart);
    return cart;
  }

  @override
  Future<void> addItem({
    required String type,
    required String id,
    bool isGift = false,
  }) async {
    final response = await _api.post(
      ApiConstants.cartItems,
      data: {'type': type, 'id': id, 'is_gift': isGift},
    );
    // Only reached on success — ApiService throws on errors.

    // The cart is all-gift or all-normal: a gift add turns every item into
    // a gift, a normal add turns every item back. The response already
    // carries the whole cart, so only mismatched items are patched.
    try {
      final data = response['data'];
      await setAllItemsGift(
        isGift,
        cart: data is Map<String, dynamic> ? CartModel.fromJson(data) : null,
      );
    } catch (_) {
      // The item itself was added; ApiService already showed the error.
    }
    CartEvents.notifyItemAdded();
    CartEvents.notifyChanged();
  }

  @override
  Future<void> setItemGift(String cartItemId, bool isGift) async {
    await _api.patch(
      '${ApiConstants.cartItems}/$cartItemId/gift',
      data: {'is_gift': isGift},
    );
  }

  @override
  Future<void> setAllItemsGift(bool isGift, {CartModel? cart}) async {
    final current = cart ?? await getCart();
    final mismatched = current.items.where((i) => i.isGift != isGift);
    await Future.wait([for (final i in mismatched) setItemGift(i.id, isGift)]);
  }

  @override
  Future<void> removeItem(String cartItemId) async {
    await _api.delete('${ApiConstants.cartItems}/$cartItemId');
    CartEvents.notifyChanged();
  }

  @override
  Future<void> applyCoupon(String code) async {
    await _api.post(ApiConstants.cartApplyCoupon, data: {'code': code});
  }

  @override
  Future<void> removeCoupon() async {
    await _api.post(ApiConstants.cartRemoveCoupon);
  }

  @override
  Future<CheckoutOrderModel> checkout(CartPaymentMethod paymentMethod) async {
    final response = await _api.post(
      ApiConstants.cartCheckout,
      data: {'payment_method': paymentMethod.apiValue},
    );
    final data = response['data'];
    CartEvents.notifyChanged();
    // A non-store checkout is paid on the spot (store orders are paid on
    // verify, which notifies again).
    LibraryEvents.notifyChanged();
    if (data is Map<String, dynamic>) {
      return CheckoutOrderModel.fromJson(data);
    }
    // A 200 without an order body still means the order went through.
    return const CheckoutOrderModel(
      id: '',
      orderNumber: '',
      summary: CartSummaryModel.empty,
    );
  }

  @override
  Future<CheckoutOrderModel> verifyApplePayment({
    required String? orderId,
    required String productId,
    required String? transactionId,
    required String? originalTransactionId,
    required String receiptData,
  }) async {
    final response = await _api.post(
      ApiConstants.verifyApplePayment,
      data: {
        'order_id': ?orderId,
        'platform': 'ios',
        'transaction_id': ?transactionId,
        'provider_transaction_id': ?transactionId,
        'original_transaction_id': ?originalTransactionId,
        'product_id': productId,
        // StoreKit 2 JWS; `receipt_data` is the backend's alias for it.
        'signed_transaction_info': receiptData,
        'receipt_data': receiptData,
      },
    );
    // Paid: the content is now in the library and out of the cart.
    CartEvents.notifyChanged();
    LibraryEvents.notifyChanged();
    final order = _verifiedOrder(response['data']);
    if (order != null) return CheckoutOrderModel.fromJson(order);
    return CheckoutOrderModel(
      id: orderId ?? '',
      orderNumber: '',
      summary: CartSummaryModel.empty,
    );
  }

  @override
  Future<CheckoutOrderModel> verifyGooglePayment({
    required String? orderId,
    required String productId,
    required String? playOrderId,
    required String purchaseToken,
  }) async {
    final response = await _api.post(
      ApiConstants.verifyGooglePayment,
      data: {
        'order_id': ?orderId,
        'platform': 'android',
        'product_id': productId,
        'transaction_id': ?playOrderId,
        'provider_transaction_id': ?playOrderId,
        'purchase_token': purchaseToken,
        'receipt_data': purchaseToken,
      },
    );
    // Paid: the content is now in the library and out of the cart.
    CartEvents.notifyChanged();
    LibraryEvents.notifyChanged();
    final order = _verifiedOrder(response['data']);
    if (order != null) return CheckoutOrderModel.fromJson(order);
    return CheckoutOrderModel(
      id: orderId ?? '',
      orderNumber: '',
      summary: CartSummaryModel.empty,
    );
  }

  /// The verify endpoints answer `data: { already_verified, order: {...} }`;
  /// a bare order in `data` is accepted too.
  static Map<String, dynamic>? _verifiedOrder(dynamic data) {
    if (data is! Map<String, dynamic>) return null;
    final order = data['order'];
    if (order is Map<String, dynamic>) return order;
    return data.containsKey('payment_status') ? data : null;
  }
}

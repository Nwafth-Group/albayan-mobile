// ============================================
// FILE: lib/fatures/cart/data/datasource/direct_purchase_remote_data_source.dart
// ============================================
//
// "Buy now": one book / issue / article / offer is bought on its own, with
// no cart. The reader sees a quote (item + summary + store product ids),
// confirms, and the order is created and paid the way cart orders were.
//
// Two backends, picked by [ApiConstants.useDirectPurchaseApi]:
//   * true  — the dedicated endpoints (docs/backend-direct-purchase.md):
//             `POST /reader/purchase/preview` and `/reader/purchase/checkout`.
//   * false — until those ship: the existing cart, used as a hidden
//             one-item basket (emptied, the item added, then checked out).
// Both answer in the cart's shapes, so the rest of the app doesn't change.

import '../../../../utils/api_client.dart';
import '../../../../utils/constants.dart';
import '../../../library/utils/library_events.dart';
import '../models/cart_item_model.dart';
import '../models/cart_model.dart';
import '../models/cart_payment_method.dart';
import '../models/checkout_order_model.dart';
import 'cart_remote_data_source.dart';

abstract class DirectPurchaseRemoteDataSource {
  /// What buying the item costs: a one-item [CartModel] (its item, and a
  /// summary carrying `apple_product_id` / `google_product_id`).
  /// [paymentMethod] lets the backend price it for the platform (store
  /// prices include VAT and take no coupon).
  Future<CartModel> preview({
    required CartItemType type,
    required String id,
    required CartPaymentMethod paymentMethod,
    bool isGift = false,
  });

  /// Creates the order for the item — paid on the spot, or pending until
  /// the store payment is verified (`apple_iap` / `google_play_iap`).
  Future<CheckoutOrderModel> checkout({
    required CartItemType type,
    required String id,
    required CartPaymentMethod paymentMethod,
    bool isGift = false,
  });
}

class DirectPurchaseRemoteDataSourceImpl
    implements DirectPurchaseRemoteDataSource {
  final ApiService _api;
  final CartRemoteDataSource _cart;

  DirectPurchaseRemoteDataSourceImpl(this._api)
    : _cart = CartRemoteDataSourceImpl(_api);

  static bool get _useApi => ApiConstants.useDirectPurchaseApi;

  @override
  Future<CartModel> preview({
    required CartItemType type,
    required String id,
    required CartPaymentMethod paymentMethod,
    bool isGift = false,
  }) async {
    if (_useApi) {
      final response = await _api.post(
        ApiConstants.purchasePreview,
        data: {
          'type': type.apiValue,
          'id': id,
          'is_gift': isGift,
          'payment_method': paymentMethod.apiValue,
        },
      );
      final data = response['data'];
      return data is Map<String, dynamic>
          ? CartModel.fromJson(data)
          : CartModel.empty;
    }

    // Cart fallback: the cart holds only the item being bought.
    final current = await _cart.getCart();
    await Future.wait([for (final i in current.items) _cart.removeItem(i.id)]);
    if (current.couponCode != null) {
      try {
        await _cart.removeCoupon();
      } catch (_) {
        // A stale coupon only affects non-store totals; carry on.
      }
    }
    await _cart.addItem(type: type.apiValue, id: id, isGift: isGift);
    return _cart.getCart();
  }

  @override
  Future<CheckoutOrderModel> checkout({
    required CartItemType type,
    required String id,
    required CartPaymentMethod paymentMethod,
    bool isGift = false,
  }) async {
    if (!_useApi) return _cart.checkout(paymentMethod);

    final response = await _api.post(
      ApiConstants.purchaseCheckout,
      data: {
        'type': type.apiValue,
        'id': id,
        'is_gift': isGift,
        'payment_method': paymentMethod.apiValue,
      },
    );
    // A non-store order is paid on the spot (store orders are paid on
    // verify, which notifies again).
    LibraryEvents.notifyChanged();
    final data = response['data'];
    if (data is Map<String, dynamic>) return CheckoutOrderModel.fromJson(data);
    return const CheckoutOrderModel(
      id: '',
      orderNumber: '',
      summary: CartSummaryModel.empty,
    );
  }
}

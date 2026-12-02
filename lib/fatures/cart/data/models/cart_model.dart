// ============================================
// FILE: lib/fatures/cart/data/models/cart_model.dart
// ============================================
//
// Parses `GET /reader/cart`'s `data`:
// { "cart_id", "items_count", "items": [...], "coupon",
//   "summary": { "subtotal", "offer_discount", "coupon_discount",
//                "tax_rate", "tax_amount", "total_amount", "currency",
//                "apple_product_id", "google_product_id" } }

import 'cart_item_model.dart';

num _parseNum(dynamic v) {
  if (v is num) return v;
  return num.tryParse(v?.toString() ?? '') ?? 0;
}

String? _nonEmpty(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

class CartSummaryModel {
  final num subtotal;
  final num offerDiscount;
  final num couponDiscount;
  final num taxRate;
  final num taxAmount;
  final num totalAmount;
  final String? currency;

  /// The App Store consumable "price tier" that pays [totalAmount] on iOS
  /// (`apple_product_id`); null when the backend didn't send one.
  final String? appleProductId;

  /// The same for Google Play on Android (`google_product_id`).
  final String? googleProductId;

  const CartSummaryModel({
    this.subtotal = 0,
    this.offerDiscount = 0,
    this.couponDiscount = 0,
    this.taxRate = 0,
    this.taxAmount = 0,
    this.totalAmount = 0,
    this.currency,
    this.appleProductId,
    this.googleProductId,
  });

  static const empty = CartSummaryModel();

  /// What an App Store / Google Play order actually costs: the store price
  /// already includes VAT and coupons don't apply, so the backend charges
  /// `subtotal - offer_discount` with no tax (backend item 3). `GET
  /// /reader/cart` doesn't know the platform, so its summary still has VAT.
  CartSummaryModel forStoreOrder() {
    final total = subtotal - offerDiscount;
    return CartSummaryModel(
      subtotal: subtotal,
      offerDiscount: offerDiscount,
      totalAmount: total < 0 ? 0 : total,
      currency: currency,
      appleProductId: appleProductId,
      googleProductId: googleProductId,
    );
  }

  factory CartSummaryModel.fromJson(Map<String, dynamic> json) {
    return CartSummaryModel(
      subtotal: _parseNum(json['subtotal']),
      offerDiscount: _parseNum(json['offer_discount']),
      couponDiscount: _parseNum(json['coupon_discount']),
      taxRate: _parseNum(json['tax_rate']),
      taxAmount: _parseNum(json['tax_amount']),
      totalAmount: _parseNum(json['total_amount']),
      currency: json['currency']?.toString(),
      appleProductId: _nonEmpty(json['apple_product_id']),
      googleProductId: _nonEmpty(json['google_product_id']),
    );
  }
}

class CartModel {
  final String cartId;
  final int itemsCount;
  final List<CartItemModel> items;

  /// The applied coupon code, if any — `coupon`'s shape beyond that wasn't
  /// documented, so only the code is read defensively.
  final String? couponCode;

  final CartSummaryModel summary;

  const CartModel({
    this.cartId = '',
    this.itemsCount = 0,
    this.items = const [],
    this.couponCode,
    this.summary = CartSummaryModel.empty,
  });

  static const empty = CartModel();

  bool get isEmpty => items.isEmpty;

  /// Every item is a gift — drives the cart's Gift switch.
  bool get allGift => items.isNotEmpty && items.every((i) => i.isGift);

  factory CartModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = (rawItems is List)
        ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(CartItemModel.fromJson)
              .toList()
        : <CartItemModel>[];

    final rawCoupon = json['coupon'];
    final couponCode = rawCoupon is Map<String, dynamic>
        ? rawCoupon['code']?.toString()
        : null;

    final rawSummary = json['summary'];
    final summary = (rawSummary is Map<String, dynamic>)
        ? CartSummaryModel.fromJson(rawSummary)
        : CartSummaryModel.empty;

    return CartModel(
      cartId: json['cart_id']?.toString() ?? '',
      itemsCount: (json['items_count'] as num?)?.toInt() ?? items.length,
      items: items,
      couponCode: couponCode,
      summary: summary,
    );
  }
}

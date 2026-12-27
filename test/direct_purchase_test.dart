// "Buy now" against the backend's documented responses for
// `POST /reader/purchase/preview` and `/reader/purchase/checkout`.

import 'package:albayan/fatures/cart/data/datasource/direct_purchase_remote_data_source.dart';
import 'package:albayan/fatures/cart/data/models/cart_item_model.dart';
import 'package:albayan/fatures/cart/data/models/cart_payment_method.dart';
import 'package:albayan/utils/api_client.dart';
import 'package:albayan/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> previewResponse({
  String? apple = 'com.albyan.app.book.bkenc6297_en',
  String? google,
  num total = 19.99,
}) => {
  'success': true,
  'message': 'تم تنفيذ العملية بنجاح.',
  'data': {
    'cart_id': null,
    'items_count': 1,
    'items': [
      {
        'id': 'item-1',
        'item_id': 'item-1',
        'item_type': 'book',
        'is_gift': false,
        'title': 'عنوان الكتاب',
        'author': 'اسم المؤلف',
        'subtitle': 'ISBN',
        'image_url': 'https://example.com/c.jpg',
        'original_price': 25,
        'offer_discount': 5.01,
        'final_price': 19.99,
        'active_offer': {
          'id': 'o1',
          'name': 'عرض خاص',
          'discount_type': 'percentage',
          'discount_value': 20,
        },
        'iap': {
          'iap_enabled': true,
          'apple_product_id': apple,
          'google_product_id': google,
        },
      },
    ],
    'coupon': null,
    'coupon_notice': null,
    'summary': {
      'subtotal': 17.38,
      'offer_discount': 0,
      'coupon_discount': 0,
      'tax_rate': 15,
      'tax_amount': 2.61,
      'total_amount': total,
      'currency': 'SAR',
      'apple_product_id': apple,
      'google_product_id': google,
    },
  },
};

Map<String, dynamic> checkoutResponse({String status = 'Pending'}) => {
  'success': true,
  'data': {
    'id': '0199a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b',
    'order_number': 'ORD-1001',
    'subtotal': 17.38,
    'offer_discount': 0,
    'coupon_discount': 0,
    'tax_rate': 15,
    'tax_amount': 2.61,
    'total_amount': 19.99,
    'currency': 'SAR',
    'apple_product_id': 'com.albyan.app.book.bkenc6297_en',
    'google_product_id': null,
    'payment_method': 'apple_iap',
    'purchase_channel': 'ios',
    'payment_status': status,
    'payment_reference': null,
    'paid_at': null,
    'is_gift': false,
    'gift_code': null,
    'coupon': null,
    'items': [
      {
        'id': 'oi-1',
        'item_id': 'item-1',
        'item_type': 'book',
        'is_gift': false,
        'title': {'ar': 'عنوان', 'en': 'Title'},
        'unit_price': 25,
        'offer_discount': 5.01,
        'final_price': 19.99,
      },
    ],
    'invoice': null,
  },
};

class FakeApi extends ApiService {
  final Map<String, dynamic> Function(String endpoint) respond;
  final calls = <(String, dynamic)>[];
  FakeApi(this.respond);

  @override
  Future<Map<String, dynamic>> post(String endpoint, {dynamic data}) async {
    calls.add((endpoint, data));
    return respond(endpoint);
  }

  @override
  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? data,
  }) async => fail('cart endpoint called: GET $endpoint');

  @override
  Future<Map<String, dynamic>> delete(String endpoint) async =>
      fail('cart endpoint called: DELETE $endpoint');
}

void main() {
  test('direct purchase API is enabled', () {
    expect(ApiConstants.useDirectPurchaseApi, isTrue);
  });

  group('preview', () {
    test('sends type/id/is_gift/payment_method and parses one item', () async {
      final api = FakeApi((_) => previewResponse());
      final quote = await DirectPurchaseRemoteDataSourceImpl(api).preview(
        type: CartItemType.book,
        id: 'book-v1',
        paymentMethod: CartPaymentMethod.appleIap,
      );

      expect(api.calls.single.$1, ApiConstants.purchasePreview);
      expect(api.calls.single.$2, {
        'type': 'book',
        'id': 'book-v1',
        'is_gift': false,
        'payment_method': 'apple_iap',
      });

      expect(quote.cartId, ''); // null cart_id
      expect(quote.items, hasLength(1));
      final item = quote.items.single;
      expect(item.type, CartItemType.book); // read from item_type
      expect(item.title, 'عنوان الكتاب');
      expect(item.newPrice, 19.99);
      expect(item.oldPrice, 25);

      // Store-priced already: total == store price, VAT split out of it.
      final s = quote.summary;
      expect(s.totalAmount, 19.99);
      expect(s.subtotal - s.offerDiscount + s.taxAmount, closeTo(19.99, .001));
      expect(s.appleProductId, 'com.albyan.app.book.bkenc6297_en');
      expect(s.googleProductId, isNull);
      expect(s.currency, 'SAR');
    });

    test('gift sends is_gift true', () async {
      final api = FakeApi((_) => previewResponse());
      await DirectPurchaseRemoteDataSourceImpl(api).preview(
        type: CartItemType.issue,
        id: 'i1',
        isGift: true,
        paymentMethod: CartPaymentMethod.googlePlayIap,
      );
      expect(api.calls.single.$2, containsPair('is_gift', true));
      expect(api.calls.single.$2, containsPair('type', 'issue'));
      expect(api.calls.single.$2, containsPair('payment_method', 'google_play_iap'));
    });

    test('unsellable item: 200 with null product id', () async {
      final api = FakeApi((_) => previewResponse(apple: null));
      final quote = await DirectPurchaseRemoteDataSourceImpl(api).preview(
        type: CartItemType.book,
        id: 'b',
        paymentMethod: CartPaymentMethod.appleIap,
      );
      expect(quote.summary.appleProductId, isNull);
      expect(quote.summary.totalAmount, greaterThan(0));
    });

    test('empty product id string is treated as missing', () async {
      final api = FakeApi((_) => previewResponse(apple: ''));
      final quote = await DirectPurchaseRemoteDataSourceImpl(api).preview(
        type: CartItemType.book,
        id: 'b',
        paymentMethod: CartPaymentMethod.appleIap,
      );
      expect(quote.summary.appleProductId, isNull);
    });

    test('API error propagates (ApiService shows the message)', () async {
      final api = FakeApi((_) => throw 'هذا العنصر متاح ومملوك بالفعل في مكتبتك.');
      expect(
        DirectPurchaseRemoteDataSourceImpl(api).preview(
          type: CartItemType.book,
          id: 'b',
          paymentMethod: CartPaymentMethod.appleIap,
        ),
        throwsA(isA<String>()),
      );
    });
  });

  group('checkout', () {
    test('posts to purchase/checkout and parses flat OrderResource', () async {
      final api = FakeApi((_) => checkoutResponse());
      final order = await DirectPurchaseRemoteDataSourceImpl(api).checkout(
        type: CartItemType.book,
        id: 'book-v1',
        paymentMethod: CartPaymentMethod.appleIap,
      );

      expect(api.calls.single.$1, ApiConstants.purchaseCheckout);
      expect(api.calls.single.$2, {
        'type': 'book',
        'id': 'book-v1',
        'is_gift': false,
        'payment_method': 'apple_iap',
      });

      expect(order.id, hasLength(36));
      expect(order.orderNumber, 'ORD-1001');
      expect(order.paymentStatus, 'Pending');
      expect(order.summary.totalAmount, 19.99);
      expect(order.appleProductId, 'com.albyan.app.book.bkenc6297_en');
      expect(order.googleProductId, isNull);
      expect(order.items.single.type, CartItemType.book);
      expect(order.items.single.titleFor('en'), 'Title');
    });

    test('zero-total order comes back Paid', () async {
      final api = FakeApi((_) => checkoutResponse(status: 'Paid'));
      final order = await DirectPurchaseRemoteDataSourceImpl(api).checkout(
        type: CartItemType.book,
        id: 'b',
        paymentMethod: CartPaymentMethod.googlePlayIap,
      );
      expect(order.paymentStatus?.toLowerCase(), 'paid');
    });
  });
}

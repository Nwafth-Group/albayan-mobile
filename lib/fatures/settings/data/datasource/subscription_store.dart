// ============================================
// FILE: lib/fatures/settings/data/datasource/subscription_store.dart
// ============================================
//
// The platform's subscription store — App Store on iOS, Google Play on
// Android — behind one interface, so the subscription screens don't care
// which one they're talking to.

import 'package:in_app_purchase/in_app_purchase.dart';

import '../models/subscription_model.dart';
import 'app_store_purchase_service.dart';
import 'google_play_purchase_service.dart';

abstract class SubscriptionStore {
  /// The store subscriptions are sold through on this device, or null
  /// (web / desktop) when they're activated through the backend directly.
  static SubscriptionStore? get current {
    if (AppStorePurchaseService.isSupported) {
      return AppStorePurchaseService.instance;
    }
    if (GooglePlayPurchaseService.isSupported) {
      return GooglePlayPurchaseService.instance;
    }
    return null;
  }

  /// The backend's `platform` value: `ios` / `android`.
  String get platform;

  /// The plan's product id in this store (`apple_product_id` /
  /// `google_product_id`), or null when it isn't sold here.
  String? productIdOf(SubscriptionPlanModel plan);

  /// Starts listening for store transactions; call once before `runApp`.
  void init();

  /// Store products (localized price) for [plans], keyed by product id.
  Future<Map<String, ProductDetails>> loadProducts(
    Iterable<SubscriptionPlanModel> plans,
  );

  /// Charges the reader for [plan] and completes once the backend has
  /// activated it. Throws `StorePurchaseException`.
  Future<UserSubscriptionModel> buy(
    SubscriptionPlanModel plan, {
    required String languageCode,
  });

  /// Re-sends the reader's active store subscriptions to the backend.
  Future<List<UserSubscriptionModel>> restore({required String languageCode});

  /// Opens the store's own manage / cancel subscription page.
  Future<void> showManageSubscriptions({String? productId});
}

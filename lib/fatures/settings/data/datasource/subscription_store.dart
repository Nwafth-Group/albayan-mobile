// ============================================
// FILE: lib/fatures/settings/data/datasource/subscription_store.dart
// ============================================
//
// The platform's subscription store — App Store on iOS, Google Play on
// Android — behind one interface, so the subscription screens don't care
// which one they're talking to.

import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../../utils/helpers.dart';
import '../models/subscription_model.dart';
import 'app_store_purchase_service.dart';
import 'google_play_purchase_service.dart';
import 'subscription_remote_data_source.dart';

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

/// Hands one store transaction to the backend and returns the subscription
/// it activated, or null when there's nothing to activate (a restored
/// transaction the backend found no active subscription for). The caller
/// finishes / acknowledges the transaction only on a non-null result.
///
/// * New purchases go to `POST /reader/subscriptions/purchase`. If that is
///   refused — typically 422 "already processed" for a transaction the
///   backend accepted before the app could finish it — the restore endpoint
///   is asked instead, so the transaction doesn't stay stuck forever.
/// * Restored transactions go to `POST /reader/subscriptions/restore`
///   first, falling back to `purchase` for one the backend never saw.
///
/// With [interactive] (the reader just tapped Subscribe) the backend's
/// error is shown; background retries stay quiet. Throws
/// [StorePurchaseException] when the transaction wasn't accepted.
Future<UserSubscriptionModel?> syncStoreTransaction(
  SubscriptionRemoteDataSource api, {
  required bool isRestore,
  required bool interactive,
  required Future<String?> Function() resolvePlanId,
  required String platform,
  required String languageCode,
  required String productId,
  String? providerTransactionId,
  String? originalTransactionId,
  String? receiptData,
}) async {
  Future<UserSubscriptionModel?> restore() => api
      .restore(
        platform: platform,
        languageCode: languageCode,
        productId: productId,
        providerTransactionId: providerTransactionId,
        originalTransactionId: originalTransactionId,
        receiptData: receiptData,
      )
      .catchError((Object _) => null);

  if (isRestore) {
    final restored = await restore();
    if (restored != null) return restored;
  }

  final planId = await resolvePlanId();
  if (planId == null) {
    if (isRestore) return null;
    throw const StorePurchaseException(StorePurchaseFailure.productNotFound);
  }

  try {
    return await api.purchase(
      planId: planId,
      platform: platform,
      languageCode: languageCode,
      productId: productId,
      providerTransactionId: providerTransactionId,
      originalTransactionId: originalTransactionId,
      receiptData: receiptData,
      showErrors: false,
    );
  } catch (e) {
    if (!isRestore) {
      final restored = await restore();
      if (restored != null) return restored;
    }
    if (isRestore) return null;
    final message = '$e';
    if (interactive) Helpers.showError(message);
    throw StorePurchaseException(StorePurchaseFailure.serverRejected, message);
  }
}

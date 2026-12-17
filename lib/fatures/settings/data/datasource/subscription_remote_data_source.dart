// ============================================
// FILE: lib/fatures/settings/data/datasource/subscription_remote_data_source.dart
// ============================================

import 'dart:io';

import 'package:albayan/utils/api_client.dart';
import 'package:albayan/utils/constants.dart';
import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';

import '../../../issues/data/models/pagination_meta.dart';
import '../models/subscription_model.dart';

abstract class SubscriptionRemoteDataSource {
  /// GET /public/subscriptions/plans
  Future<List<SubscriptionPlanModel>> getPlans({required String languageCode});

  /// GET /reader/subscriptions/current — null when the reader has none.
  Future<UserSubscriptionModel?> getCurrent({required String languageCode});

  /// GET /reader/subscriptions/history?page=
  Future<({List<UserSubscriptionModel> items, PaginationMeta meta})>
  getHistory({required int page, required String languageCode});

  /// POST /reader/subscriptions/purchase
  ///
  /// [receiptData] is the store's proof of purchase: StoreKit 2's signed
  /// transaction (JWS) on iOS, the Play purchase token on Android.
  Future<UserSubscriptionModel> purchase({
    required String planId,
    required String platform,
    required String languageCode,
    String? productId,
    String? providerTransactionId,
    String? originalTransactionId,
    String? receiptData,
    bool showErrors = true,
  });

  /// POST /reader/subscriptions/restore — asks the backend to look the
  /// store subscription up again (App Store Server API / Play Developer
  /// API). Null when it found no active subscription. Never shows a
  /// snackbar; throws the backend's message on other failures.
  Future<UserSubscriptionModel?> restore({
    required String platform,
    required String languageCode,
    String? productId,
    String? providerTransactionId,
    String? originalTransactionId,
    String? receiptData,
  });

  /// POST /reader/subscriptions/cancel-auto-renew — only for subscriptions
  /// the backend bills itself (web). Store subscriptions are cancelled in
  /// the App Store / Google Play.
  Future<void> cancelAutoRenew();
}

class SubscriptionRemoteDataSourceImpl implements SubscriptionRemoteDataSource {
  final ApiService _api;

  SubscriptionRemoteDataSourceImpl(this._api);

  @override
  Future<List<SubscriptionPlanModel>> getPlans({
    required String languageCode,
  }) async {
    final response = await _api.get(
      ApiConstants.subscriptionPlans,
      // Mobile apps get the plans sold through the stores.
      queryParameters: _isMobile ? const {'platform': 'mobile'} : null,
    );
    // A bare list today; accept `{items: [...]}` too, like other lists.
    final data = response['data'];
    final items = data is List
        ? data
        : (data is Map ? data['items'] : null) is List
        ? data['items'] as List
        : const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(
          (j) => SubscriptionPlanModel.fromJson(j, languageCode: languageCode),
        )
        .toList();
  }

  @override
  Future<UserSubscriptionModel?> getCurrent({
    required String languageCode,
  }) async {
    final Response response;
    try {
      // A reader without a subscription may get a 404 instead of
      // `data: null` — both mean "no current subscription".
      response = await _api.dio.get(
        ApiConstants.currentSubscription,
        options: Options(
          validateStatus: (s) => s != null && (s < 300 || s == 404),
        ),
      );
    } on DioException catch (e) {
      throw _messageOf(e);
    }
    final body = response.data;
    final data = body is Map ? body['data'] : null;
    return data is Map<String, dynamic> && data.isNotEmpty
        ? UserSubscriptionModel.fromJson(data, languageCode: languageCode)
        : null;
  }

  @override
  Future<({List<UserSubscriptionModel> items, PaginationMeta meta})>
  getHistory({required int page, required String languageCode}) async {
    final response = await _api.get(
      ApiConstants.subscriptionHistory,
      queryParameters: {'page': page},
    );
    final data = response['data'];

    // Accept both a bare list and a paginated `{items, meta}` envelope.
    final rawItems = data is List
        ? data
        : data is Map
        ? (data['items'] ?? data['data'])
        : null;
    final rawMeta = data is Map ? data['meta'] : response['meta'];

    return (
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(
                  (j) => UserSubscriptionModel.fromJson(
                    j,
                    languageCode: languageCode,
                  ),
                )
                .toList()
          : const <UserSubscriptionModel>[],
      meta: rawMeta is Map<String, dynamic>
          ? PaginationMeta.fromJson(rawMeta)
          : PaginationMeta.empty,
    );
  }

  @override
  Future<UserSubscriptionModel> purchase({
    required String planId,
    required String platform,
    required String languageCode,
    String? productId,
    String? providerTransactionId,
    String? originalTransactionId,
    String? receiptData,
    bool showErrors = true,
  }) async {
    final body = {
      'plan_id': planId,
      'platform': platform,
      'product_id': ?productId,
      'provider_transaction_id': ?providerTransactionId,
      'original_transaction_id': ?originalTransactionId,
      'receipt_data': ?receiptData,
    };
    final Map<String, dynamic> response;
    if (showErrors) {
      response = await _api.post(ApiConstants.purchaseSubscription, data: body);
    } else {
      try {
        final r = await _api.dio.post(
          ApiConstants.purchaseSubscription,
          data: body,
        );
        response = r.data is Map<String, dynamic> ? r.data : const {};
      } on DioException catch (e) {
        throw _messageOf(e);
      }
    }
    final data = response['data'];
    return UserSubscriptionModel.fromJson(
      data is Map<String, dynamic> ? data : const {},
      languageCode: languageCode,
    );
  }

  @override
  Future<UserSubscriptionModel?> restore({
    required String platform,
    required String languageCode,
    String? productId,
    String? providerTransactionId,
    String? originalTransactionId,
    String? receiptData,
  }) async {
    final Response response;
    try {
      response = await _api.dio.post(
        ApiConstants.restoreSubscription,
        data: {
          'platform': platform,
          'product_id': ?productId,
          'transaction_id': ?providerTransactionId,
          'provider_transaction_id': ?providerTransactionId,
          // Android: the Play purchase token (also sent as receipt_data).
          if (platform == 'android') 'purchase_token': ?receiptData,
          'original_transaction_id': ?originalTransactionId,
          'receipt_data': ?receiptData,
        },
        // 404 / 422 = nothing active to restore.
        options: Options(
          validateStatus: (s) => s != null && (s < 300 || s == 404 || s == 422),
        ),
      );
    } on DioException catch (e) {
      throw _messageOf(e);
    }
    if ((response.statusCode ?? 0) >= 300) return null;
    final body = response.data;
    final data = body is Map ? body['data'] : null;
    if (data is! Map<String, dynamic> || data.isEmpty) return null;
    final sub = UserSubscriptionModel.fromJson(
      data,
      languageCode: languageCode,
    );
    return sub.isActive ? sub : null;
  }

  @override
  Future<void> cancelAutoRenew() async {
    await _api.post(ApiConstants.cancelSubscriptionAutoRenew);
  }

  static bool get _isMobile =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  static String _messageOf(DioException e) {
    final data = e.response?.data;
    final message = data is Map ? data['message']?.toString() : null;
    return (message != null && message.trim().isNotEmpty)
        ? message
        : AppStrings.somethingWentWrong.tr();
  }
}

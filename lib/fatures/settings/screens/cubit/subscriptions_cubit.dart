// ============================================
// FILE: lib/fatures/settings/screens/cubit/subscriptions_cubit.dart
// ============================================

import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../utils/constants.dart';
import '../../../../utils/shared_pref_helper.dart';
import '../../data/datasource/app_store_purchase_service.dart'
    show StorePurchaseException, StorePurchaseFailure;
import '../../data/datasource/google_play_purchase_service.dart';
import '../../data/datasource/subscription_store.dart';
import '../../data/datasource/subscription_remote_data_source.dart';
import '../../data/models/subscription_model.dart';
import '../../../../utils/safe_emit.dart';

part 'subscriptions_state.dart';

/// My Subscriptions — the current subscription plus the plans offered in
/// the Upgrade sheet, and the purchase call.
class SubscriptionsCubit extends Cubit<SubscriptionsState>
    with SafeEmitMixin<SubscriptionsState> {
  final SubscriptionRemoteDataSource dataSource;
  final String languageCode;

  SubscriptionsCubit(this.dataSource, {required this.languageCode})
    : super(const SubscriptionsState());

  bool _isFetching = false;

  Future<void> load() => _fetch();

  /// Pull-to-refresh: keeps the current content on screen while re-fetching.
  Future<void> refresh() => _fetch(silent: true);

  Future<void> _fetch({bool silent = false}) async {
    if (_isFetching) return;
    _isFetching = true;
    if (!silent) {
      emit(state.copyWith(status: SubscriptionsStatus.loading, error: null));
    }

    // Plans are optional for this page (only the sheet needs them), so a
    // failure there doesn't fail the whole screen.
    final plansFuture = _getPlans().then<List<SubscriptionPlanModel>?>(
      (p) => p,
      onError: (_) => null,
    );

    try {
      final current = await dataSource.getCurrent(languageCode: languageCode);
      final plans = await plansFuture;
      if (isClosed) return;
      emit(
        state.copyWith(
          status: SubscriptionsStatus.success,
          current: current,
          clearCurrent: current == null,
          plans: plans ?? state.plans,
        ),
      );
      _syncCachedUser(current);
    } catch (e) {
      final plans = await plansFuture;
      if (isClosed) return;
      emit(
        state.copyWith(
          status: state.status == SubscriptionsStatus.success
              ? SubscriptionsStatus.success
              : SubscriptionsStatus.failure,
          plans: plans ?? state.plans,
          error: e.toString(),
        ),
      );
    } finally {
      _isFetching = false;
    }
  }

  /// Retries just the plans (for the Upgrade sheet's error state).
  Future<void> loadPlans() async {
    try {
      final plans = await _getPlans();
      if (!isClosed) emit(state.copyWith(plans: plans));
    } catch (_) {}
  }

  /// The backend plans. On iOS / Android only plans sold through the
  /// App Store / Google Play are offered (both stores require their own
  /// billing for digital subscriptions), each with the store's localized
  /// price.
  Future<List<SubscriptionPlanModel>> _getPlans() async {
    final plans = await dataSource.getPlans(languageCode: languageCode);
    final store = SubscriptionStore.current;
    if (store == null) return plans;

    final products = await store
        .loadProducts(plans)
        .catchError((_) => const <String, Never>{});
    final sold = [
      for (final p in plans)
        if (products[store.productIdOf(p)] != null) p,
    ];
    if (!isClosed) {
      emit(
        state.copyWith(
          storePrices: {
            for (final p in sold) p.id: products[store.productIdOf(p)]!.price,
          },
        ),
      );
    }
    return sold;
  }

  /// Activates [plan]; returns true on success. API errors are already
  /// surfaced as a snackbar by `ApiService.post`; App Store errors are
  /// returned through [SubscriptionsState.error].
  ///
  /// On iOS / Android this opens the store's payment sheet and the backend
  /// receives the store's proof of purchase.
  Future<bool> purchase(SubscriptionPlanModel plan) async {
    if (state.isPurchasing) return false;
    // An active subscription from another store (or the web) can't be
    // replaced from here — buying would bill the reader twice.
    final current = state.current;
    final store = SubscriptionStore.current;
    if (store != null &&
        current != null &&
        current.isActive &&
        current.platform != store.platform) {
      return false;
    }
    emit(state.copyWith(isPurchasing: true, error: null));
    try {
      final store = SubscriptionStore.current;
      if (store != null) {
        await store.buy(plan, languageCode: languageCode);
      } else {
        // Web / desktop: no store — the backend activates it directly.
        await dataSource.purchase(
          planId: plan.id,
          platform: _platform,
          languageCode: languageCode,
        );
      }
      if (isClosed) return true;
      emit(state.copyWith(isPurchasing: false));
      await refresh();
      return true;
    } on StorePurchaseException catch (e) {
      if (!isClosed) {
        // serverRejected: the backend's own message (ApiService's snackbar
        // for it is hidden behind the plan sheet).
        final message = storeErrorMessage(e) ??
            (e.reason == StorePurchaseFailure.serverRejected
                ? e.message
                : null);
        emit(state.copyWith(isPurchasing: false, error: message));
      }
      return false;
    } catch (e) {
      if (!isClosed) {
        emit(state.copyWith(isPurchasing: false, error: e.toString()));
      }
      return false;
    }
  }

  /// Re-sends this store's subscriptions to the backend (App Review
  /// guideline 3.1.1). Returns how many were restored; throws
  /// [StorePurchaseException].
  Future<int> restorePurchases() async {
    final store = SubscriptionStore.current;
    if (store == null) return 0;
    final restored = await store.restore(languageCode: languageCode);
    await refresh();
    return restored.length;
  }

  /// Stops auto-renewal of a subscription the backend bills itself (web).
  /// Errors are shown by `ApiService.post`; returns true on success.
  Future<bool> cancelAutoRenew() async {
    try {
      await dataSource.cancelAutoRenew();
    } catch (_) {
      return false;
    }
    await refresh();
    return true;
  }

  static String get _platform {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'web';
  }

  /// Keeps the cached profile's `have_subscription` flag (used by the home
  /// greeting badge) in step with what the API just returned.
  void _syncCachedUser(UserSubscriptionModel? current) {
    final user = SharedPrefHelper.getUser();
    if (user == null) return;
    final active = current?.isActive ?? false;
    if (user.haveSubscription == active) return;
    SharedPrefHelper.saveUser(
      user.copyWith(
        haveSubscription: active,
        subscriptionStatus: active ? 'Active' : null,
      ),
    );
  }
}

/// User-facing text for a failed store purchase; null when the reader
/// simply cancelled (nothing to show).
String? storeErrorMessage(StorePurchaseException e) => switch (e.reason) {
  StorePurchaseFailure.cancelled || StorePurchaseFailure.serverRejected => null,
  StorePurchaseFailure.unavailable =>
    (GooglePlayPurchaseService.isSupported
            ? AppStrings.playStoreUnavailable
            : AppStrings.storeUnavailable)
        .tr(),
  StorePurchaseFailure.productNotFound =>
    (GooglePlayPurchaseService.isSupported
            ? AppStrings.playProductNotFound
            : AppStrings.storeProductNotFound)
        .tr(),
  StorePurchaseFailure.pending => AppStrings.purchasePending.tr(),
  StorePurchaseFailure.failed =>
    (e.message?.trim().isNotEmpty ?? false)
        ? e.message
        : AppStrings.somethingWentWrong.tr(),
};

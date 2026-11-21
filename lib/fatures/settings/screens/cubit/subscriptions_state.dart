// ============================================
// FILE: lib/fatures/settings/screens/cubit/subscriptions_state.dart
// ============================================

part of 'subscriptions_cubit.dart';

enum SubscriptionsStatus { initial, loading, success, failure }

class SubscriptionsState extends Equatable {
  final SubscriptionsStatus status;
  final UserSubscriptionModel? current;
  final List<SubscriptionPlanModel> plans;
  final bool isPurchasing;
  final String? error;

  /// iOS only: plan id → the App Store's localized price ("SAR 19.99"),
  /// which must be shown instead of the backend price.
  final Map<String, String> storePrices;

  const SubscriptionsState({
    this.status = SubscriptionsStatus.initial,
    this.current,
    this.plans = const [],
    this.isPurchasing = false,
    this.error,
    this.storePrices = const {},
  });

  /// The plan the current subscription belongs to, if it's still offered.
  SubscriptionPlanModel? get currentPlan {
    final id = current?.planId;
    if (id == null) return null;
    for (final p in plans) {
      if (p.id == id) return p;
    }
    return null;
  }

  SubscriptionsState copyWith({
    SubscriptionsStatus? status,
    UserSubscriptionModel? current,
    bool clearCurrent = false,
    List<SubscriptionPlanModel>? plans,
    bool? isPurchasing,
    String? error,
    Map<String, String>? storePrices,
  }) {
    return SubscriptionsState(
      status: status ?? this.status,
      current: clearCurrent ? null : (current ?? this.current),
      plans: plans ?? this.plans,
      isPurchasing: isPurchasing ?? this.isPurchasing,
      error: error,
      storePrices: storePrices ?? this.storePrices,
    );
  }

  @override
  List<Object?> get props => [
    status,
    current,
    plans,
    isPurchasing,
    error,
    storePrices,
  ];
}

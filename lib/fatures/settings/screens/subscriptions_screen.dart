// ============================================
// FILE: lib/fatures/settings/screens/subscriptions_screen.dart
// ============================================

import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../utils/api_client.dart';
import '../../../utils/app_navigator.dart';
import '../../../utils/constants.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/custom_button.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/loading_widget.dart';
import '../data/datasource/subscription_store.dart';
import '../data/datasource/subscription_remote_data_source.dart';
import '../data/models/subscription_model.dart';
import 'cubit/subscriptions_cubit.dart';
import 'subscription_history_screen.dart';
import 'widgets/settings_widgets.dart';
import 'widgets/subscription_widgets.dart';

/// My Subscriptions — `GET /reader/subscriptions/current`, with the
/// Upgrade Plan sheet (`/public/subscriptions/plans` + `purchase`).
class SubscriptionsScreen extends StatelessWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => SubscriptionsCubit(
        SubscriptionRemoteDataSourceImpl(ApiService()),
        languageCode: context.locale.languageCode,
      )..load(),
      child: const _SubscriptionsView(),
    );
  }
}

class _SubscriptionsView extends StatelessWidget {
  const _SubscriptionsView();

  /// Store subscriptions are cancelled / changed from the store's own
  /// account page: Apple's in-app manage sheet (iOS 15+) or the Play Store
  /// page of [plan]'s subscription.
  Future<void> _manage(SubscriptionPlanModel? plan) async {
    final store = SubscriptionStore.current;
    if (store != null) {
      try {
        await store.showManageSubscriptions(
          productId: plan == null ? null : store.productIdOf(plan),
        );
        return;
      } catch (_) {
        // Fall through to the store's account page.
      }
    }
    final Uri? url;
    if (!kIsWeb && Platform.isIOS) {
      url = Uri.parse('https://apps.apple.com/account/subscriptions');
    } else if (!kIsWeb && Platform.isAndroid) {
      url = Uri.parse('https://play.google.com/store/account/subscriptions');
    } else {
      url = null;
    }
    if (url == null ||
        !await launchUrl(url, mode: LaunchMode.externalApplication)) {
      Helpers.showError(AppStrings.featureComingSoon.tr());
    }
  }

  Future<void> _cancelAutoRenew(BuildContext context) async {
    final cubit = context.read<SubscriptionsCubit>();
    final confirmed = await showSettingsSheet(
      context,
      title: AppStrings.cancelAutoRenew.tr(),
      message: AppStrings.cancelAutoRenewConfirm.tr(),
      primaryText: AppStrings.cancelAutoRenew.tr(),
      secondaryText: AppStrings.cancel.tr(),
    );
    if (confirmed != true || !context.mounted) return;
    Helpers.showLoadingDialog(context);
    final ok = await cubit.cancelAutoRenew();
    if (!context.mounted) return;
    Helpers.hideLoadingDialog(context);
    if (ok) Helpers.showInfo(context, AppStrings.autoRenewCancelled.tr());
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SubscriptionsCubit, SubscriptionsState>(
      builder: (context, state) {
        final cubit = context.read<SubscriptionsCubit>();
        final current = state.current;
        final loaded = state.status == SubscriptionsStatus.success;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: SettingsAppBar(
            title: AppStrings.mySubscriptions.tr(),
            actions: [
              IconButton(
                onPressed: () => showUpgradePlanSheet(context),
                icon: const HugeIcon(
                  icon: HugeIcons.strokeRoundedShield01,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              IconButton(
                onPressed: () =>
                    AppNavigator.push(const SubscriptionHistoryScreen()),
                icon: const HugeIcon(
                  icon: HugeIcons.strokeRoundedWorkHistory,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
            ],
          ),
          body: switch (state.status) {
            SubscriptionsStatus.initial ||
            SubscriptionsStatus.loading => const LoadingIndicator(),
            SubscriptionsStatus.failure => _Refreshable(
              onRefresh: cubit.refresh,
              child: EmptyState(
                icon: Icons.error_outline,
                title: AppStrings.somethingWentWrong.tr(),
                subtitle: state.error ?? AppStrings.pleaseTryAgain.tr(),
                action: CustomButton(
                  text: AppStrings.retry.tr(),
                  onPressed: cubit.load,
                ),
              ),
            ),
            SubscriptionsStatus.success when current == null => _Refreshable(
              onRefresh: cubit.refresh,
              child: EmptyState(
                icon: Icons.workspace_premium_outlined,
                title: AppStrings.noSubscriptionTitle.tr(),
                subtitle: AppStrings.noSubscriptionDesc.tr(),
              ),
            ),
            SubscriptionsStatus.success => RefreshIndicator(
              color: AppColors.primary,
              onRefresh: cubit.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _SubscriptionCard(
                    subscription: current!,
                    plan: state.currentPlan,
                    storePrice: state.storePrices[current.planId],
                  ),
                  // Web subscriptions are billed by the backend, so it can
                  // stop their renewal; store ones are cancelled in the store.
                  if (current.isActive &&
                      current.isAutoRenew &&
                      current.platform == 'web')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton(
                        onPressed: () => _cancelAutoRenew(context),
                        child: Text(
                          AppStrings.cancelAutoRenew.tr(),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          },
          bottomNavigationBar: !loaded
              ? null
              : subscriptionManagedElsewhere(current)
              // Bought through another store — no buying here, just why.
              ? _ManagedElsewhereNotice(
                  message: subscriptionManagedElsewhereMessage(current),
                )
              : current?.isActive == true &&
                    FeatureFlags.manageSubscriptionEnabled &&
                    current?.platform != null &&
                    current?.platform == SubscriptionStore.current?.platform
              ? SettingsButtonPair(
                  secondaryText: AppStrings.subUpgrade.tr(),
                  primaryText: AppStrings.manageSubscription.tr(),
                  onSecondary: () => showUpgradePlanSheet(context),
                  onPrimary: () => _manage(state.currentPlan),
                )
              : current?.isActive == true
              // Manage is hidden → Upgrade on its own.
              ? SettingsBottomButton(
                  text: AppStrings.subUpgrade.tr(),
                  onPressed: () => showUpgradePlanSheet(context),
                )
              : SettingsBottomButton(
                  text: AppStrings.subscribeNow.tr(),
                  onPressed: () => showUpgradePlanSheet(context),
                ),
        );
      },
    );
  }
}

class _ManagedElsewhereNotice extends StatelessWidget {
  final String message;
  const _ManagedElsewhereNotice({required this.message});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.accentPale,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, size: 18, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Refreshable extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const _Refreshable({required this.onRefresh, required this.child});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final UserSubscriptionModel subscription;
  final SubscriptionPlanModel? plan;

  /// The store's localized price, shown instead of the backend's SAR
  /// price when this subscription is sold through the device's store.
  final String? storePrice;

  const _SubscriptionCard({
    required this.subscription,
    this.plan,
    this.storePrice,
  });

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('dd/MM/yyyy');
    String fmt(DateTime? d) => d == null ? '-' : date.format(d);
    final s = subscription;

    final (statusFg, statusBg) = s.isActive
        ? (const Color(0xFF3FA564), const Color(0xFFDDF3E4))
        : (AppColors.primary, AppColors.accentPale);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: settingsCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan?.name ?? s.planName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  subscriptionStatusLabel(s.status),
                  style: TextStyle(fontSize: 10, color: statusFg),
                ),
              ),
            ],
          ),
          Text(
            AppStrings.monthsCount.tr(
              namedArgs: {'count': '${s.durationMonths}'},
            ),
            style: const TextStyle(fontSize: 10, color: AppColors.primary),
          ),
          const SizedBox(height: 10),
          _InfoRow(AppStrings.startDate.tr(), fmt(s.startDate)),
          _InfoRow(AppStrings.endDate.tr(), fmt(s.endDate)),
          if (s.isAutoRenew && s.renewalDate != null)
            _InfoRow(AppStrings.autoRenewal.tr(), fmt(s.renewalDate)),
          _InfoRow(
            AppStrings.renewsOn.tr(),
            (s.isAutoRenew ? AppStrings.toggleOn : AppStrings.toggleOff).tr(),
          ),
          const SizedBox(height: 4),
          const Divider(height: 1, color: settingsBorder),
          const SizedBox(height: 14),
          SubscriptionPlanCard(
            price: s.price ?? plan?.price,
            currency: s.currency ?? plan?.currency,
            priceLabel: s.platform == SubscriptionStore.current?.platform
                ? storePrice
                : null,
            title: s.planName,
            period: subscriptionDurationLabel(s.duration, s.durationMonths),
            features: plan != null
                ? planFeatures(plan!)
                : subscriptionFeatures(s),
            badge: AppStrings.subCurrentPlan.tr(),
            highlighted: true,
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, color: AppColors.textPrimary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text('$label :', style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

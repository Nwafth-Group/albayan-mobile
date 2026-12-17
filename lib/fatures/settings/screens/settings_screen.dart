// ============================================
// FILE: lib/fatures/settings/screens/settings_screen.dart
// ============================================

import 'package:albayan/fatures/auth/data/datasource/auth_remote_datasource.dart';
import 'package:albayan/fatures/auth/screens/cubit/auth_cubit.dart';
import 'package:albayan/fatures/auth/screens/cubit/auth_state.dart';
import 'package:albayan/fatures/auth/screens/login_screen.dart';
import 'package:albayan/fatures/issues/screens/archive_years_screen.dart';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../utils/api_client.dart';
import '../../../utils/app_navigator.dart';
import '../../../utils/constants.dart';
import '../../../utils/helpers.dart';
import '../../../utils/link_launcher.dart';
import '../../../utils/shared_pref_helper.dart';
import '../../cart/data/datasource/app_store_order_payment_service.dart';
import '../../cart/data/datasource/google_play_order_payment_service.dart';
import '../data/datasource/app_store_purchase_service.dart';
import '../data/datasource/google_play_purchase_service.dart';
import 'cubit/subscriptions_cubit.dart' show storeErrorMessage;
import 'about_us_screen.dart';
import 'change_language_screen.dart';
import 'change_password_screen.dart';
import 'contact_us_screen.dart';
import 'orders_screen.dart';
import 'privacy_policy_screen.dart';
import 'profile_screen.dart';
import 'redeem_gift_screen.dart';
import 'subscriptions_screen.dart';
import 'terms_conditions_screen.dart';
import 'widgets/settings_widgets.dart';

class SettingsScreen extends StatelessWidget {
  /// Back arrow action — the Settings tab uses it to return to Home.
  final VoidCallback? onBack;

  const SettingsScreen({Key? key, this.onBack}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AuthCubit(AuthRemoteDataSource(ApiService())),
      child: _SettingsBody(onBack: onBack),
    );
  }
}

class _SettingsBody extends StatelessWidget {
  final VoidCallback? onBack;
  const _SettingsBody({this.onBack});

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showSettingsSheet(
      context,
      title: AppStrings.logoutTitle.tr(),
      titleColor: AppColors.primary,
      message: AppStrings.logoutQuestion.tr(),
      secondaryText: AppStrings.cancel.tr(),
      primaryText: AppStrings.yesLogout.tr(),
    );
    if (confirmed == true && context.mounted) {
      context.read<AuthCubit>().logout();
    }
  }

  /// iOS: re-sends the Apple ID's active App Store subscriptions to the
  /// backend (new device / reinstall), plus any cart-order payment that was
  /// charged but never confirmed. Android: the same for the Google
  /// account's Play subscriptions and order payments. Elsewhere there's
  /// nothing to restore.
  Future<void> _restorePurchases(BuildContext context) async {
    var restoredAny = false;
    final languageCode = context.locale.languageCode;
    final restores = <Future<List<Object>> Function()>[
      if (AppStorePurchaseService.isSupported) ...[
        () => AppStorePurchaseService.instance.restore(
          languageCode: languageCode,
        ),
        // Cart orders Apple charged but the backend never confirmed.
        () => AppStoreOrderPaymentService.instance.retryUnfinished(),
      ],
      if (GooglePlayPurchaseService.isSupported) ...[
        () => GooglePlayPurchaseService.instance.restore(
          languageCode: languageCode,
        ),
        // Cart orders Play charged but the backend never confirmed.
        () => GooglePlayOrderPaymentService.instance.retryUnfinished(),
      ],
    ];
    if (restores.isNotEmpty) {
      Helpers.showLoadingDialog(context);
      try {
        final results =
            await Future.wait<List<Object>>([
              for (final restore in restores) restore(),
            ]).whenComplete(() {
              if (context.mounted) Helpers.hideLoadingDialog(context);
            });
        restoredAny = results.any((r) => r.isNotEmpty);
      } on StorePurchaseException catch (e) {
        final message = storeErrorMessage(e);
        if (message != null) Helpers.showError(message);
        return;
      } catch (e) {
        Helpers.showError(e.toString());
        return;
      }
    }
    if (!context.mounted) return;
    final backHome = await showSettingsSheet(
      context,
      title: AppStrings.restorePurchases.tr(),
      message:
          (restoredAny
                  ? AppStrings.purchasesRestored
                  : AppStrings.noPurchasesRestored)
              .tr(),
      primaryText: AppStrings.backToHome.tr(),
    );
    if (backHome == true) onBack?.call();
  }

  /// The store page where the app is rated — the review lives in the store,
  /// so nothing is collected (and thrown away) in the app. Null where there's
  /// no store page to open (iOS without [FeatureFlags.appStoreId], desktop).
  static String? get _rateUrl {
    if (kIsWeb || !FeatureFlags.rateAppEnabled) return null;
    if (Platform.isAndroid) {
      return 'https://play.google.com/store/apps/details?id='
          '${GooglePlayConfig.packageName}';
    }
    final appStoreId = FeatureFlags.appStoreId;
    if (Platform.isIOS && appStoreId != null) {
      return 'https://apps.apple.com/app/id$appStoreId?action=write-review';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = SharedPrefHelper.isLoggedIn();

    return BlocListener<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is LogoutSuccess) {
          AppNavigator.pushAndRemoveUntil(const LoginScreen());
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: SettingsAppBar(
          title: AppStrings.settingsTitle.tr(),
          showBack: onBack != null,
          onBack: onBack,
          centerTitle: true,
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _SectionLabel(AppStrings.settingsGeneral.tr()),
            if (isLoggedIn) ...[
              _SettingsTile(
                icon: HugeIcons.strokeRoundedUserCircle,
                title: AppStrings.myProfile.tr(),
                onTap: () => AppNavigator.push(const ProfileScreen()),
              ),
              _SettingsTile(
                icon: HugeIcons.strokeRoundedCrown,
                title: AppStrings.mySubscriptions.tr(),
                onTap: () => AppNavigator.push(const SubscriptionsScreen()),
              ),
              _SettingsTile(
                icon: HugeIcons.strokeRoundedShoppingBag01,
                title: AppStrings.myOrder.tr(),
                onTap: () => AppNavigator.push(const OrdersScreen()),
              ),
            ],
            _SettingsTile(
              icon: HugeIcons.strokeRoundedArchive,
              title: AppStrings.settingsArchive.tr(),
              onTap: () => AppNavigator.push(const ArchiveYearsScreen()),
            ),
            if (isLoggedIn) ...[
              _SettingsTile(
                icon: HugeIcons.strokeRoundedRefresh,
                title: AppStrings.restorePurchases.tr(),
                onTap: () => _restorePurchases(context),
              ),
              if (FeatureFlags.redeemGiftEnabled)
                _SettingsTile(
                  icon: HugeIcons.strokeRoundedGift,
                  title: AppStrings.redeemGift.tr(),
                  onTap: () => AppNavigator.push(const RedeemGiftScreen()),
                ),
              _SettingsTile(
                icon: HugeIcons.strokeRoundedKey01,
                title: AppStrings.changePassword.tr(),
                onTap: () => AppNavigator.push(const ChangePasswordScreen()),
              ),
            ],
            _SettingsTile(
              icon: HugeIcons.strokeRoundedGlobe02,
              title: AppStrings.language.tr(),
              onTap: () => AppNavigator.push(const ChangeLanguageScreen()),
            ),
            const SizedBox(height: 8),
            _SectionLabel(AppStrings.settingsAbout.tr()),
            _SettingsTile(
              icon: HugeIcons.strokeRoundedHeadset,
              title: AppStrings.contactUs.tr(),
              onTap: () => AppNavigator.push(const ContactUsScreen()),
            ),
            _SettingsTile(
              icon: HugeIcons.strokeRoundedInformationCircle,
              title: AppStrings.aboutUs.tr(),
              onTap: () => AppNavigator.push(const AboutUsScreen()),
            ),
            if (_rateUrl != null)
              _SettingsTile(
                icon: HugeIcons.strokeRoundedStar,
                title: AppStrings.rateApplication.tr(),
                onTap: () => LinkLauncher.openUrl(_rateUrl),
              ),
            _SettingsTile(
              icon: HugeIcons.strokeRoundedSecurityCheck,
              title: AppStrings.privacyPolicy.tr(),
              onTap: () => AppNavigator.push(const PrivacyPolicyScreen()),
            ),
            _SettingsTile(
              icon: HugeIcons.strokeRoundedFile01,
              title: AppStrings.termsConditions.tr(),
              onTap: () => AppNavigator.push(const TermsConditionsScreen()),
            ),
            if (isLoggedIn)
              _SettingsTile(
                icon: HugeIcons.strokeRoundedLogout03,
                title: AppStrings.logout.tr(),
                showArrow: false,
                onTap: () => _confirmLogout(context),
              )
            else
              _SettingsTile(
                icon: HugeIcons.strokeRoundedLogout03,
                title: AppStrings.login.tr(),
                showArrow: false,
                onTap: () =>
                    AppNavigator.pushAndRemoveUntil(const LoginScreen()),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String title;
  final VoidCallback onTap;
  final bool showArrow;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            HugeIcon(icon: icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  color: showArrow ? AppColors.textPrimary : AppColors.primary,
                ),
              ),
            ),
            if (showArrow)
              Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: AppColors.accentPale,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isRtl ? Icons.arrow_back : Icons.arrow_forward,
                  size: 12,
                  color: AppColors.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

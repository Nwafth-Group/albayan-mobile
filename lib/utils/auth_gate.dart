// ============================================
// FILE: lib/utils/auth_gate.dart
// ============================================

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../fatures/auth/screens/login_screen.dart';
import 'app_navigator.dart';
import 'constants.dart';
import 'shared_pref_helper.dart';

/// Guards actions that need a reader account (cart, library, favorites…).
///
/// A guest must never reach a `/reader/...` endpoint: its 401 makes
/// `ApiService` treat the session as expired and reset the app to the login
/// screen. Instead the guest gets a snackbar with a "Log in" action.
class AuthGate {
  AuthGate._();

  /// True for a logged-in reader; for a guest, shows [messageKey] (an
  /// `AppStrings` key) with a "Log in" action and returns false.
  static bool requireLogin(String messageKey) {
    if (SharedPrefHelper.isLoggedIn()) return true;
    AppNavigator.showSnackBar(
      messageKey.tr(),
      action: SnackBarAction(
        label: AppStrings.login.tr(),
        textColor: AppColors.accentLight,
        onPressed: () => AppNavigator.push(const LoginScreen()),
      ),
    );
    return false;
  }
}

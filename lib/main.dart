import 'package:albayan/fatures/onboarding/screens/splash_screen.dart';
import 'package:albayan/fatures/cart/data/datasource/app_store_order_payment_service.dart';
import 'package:albayan/fatures/cart/data/datasource/google_play_order_payment_service.dart';
import 'package:albayan/fatures/settings/data/datasource/app_store_purchase_service.dart';
import 'package:albayan/fatures/settings/data/datasource/google_play_purchase_service.dart';
import 'package:albayan/utils/app_navigator.dart';
import 'package:albayan/utils/constants.dart';
import 'package:albayan/utils/localization/api_translations_loader.dart';
import 'package:albayan/utils/localization/app_languages.dart';
import 'package:albayan/utils/shared_pref_helper.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  // Locale date symbols (month names) for Helpers.formatDisplayDate.
  await initializeDateFormatting();

  // ── Initialize SharedPreferences before runApp ────────────────
  final prefs = await SharedPreferences.getInstance();
  SharedPrefHelper.init(prefs);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // ── Languages: last cached `/public/languages` list (ar/en at first),
  //    refreshed in the background so Admin-Panel additions show up ──
  AppLanguages.init();
  AppLanguages.refresh();

  // ── Restore the cached language (onboarding / settings) ───────
  final savedLng = await SharedPrefHelper.getLng();
  final startLocale = AppLanguages.supportedLocales.value
      .where((l) => l.languageCode == savedLng)
      .firstOrNull;
  if (startLocale != null) lang = startLocale.languageCode;

  // ── App Store purchases: deliver transactions left unfinished ──
  AppStorePurchaseService.instance.init(); // subscriptions
  AppStoreOrderPaymentService.instance.init(); // cart orders
  GooglePlayPurchaseService.instance.init(); // Android subscriptions
  GooglePlayOrderPaymentService.instance.init(); // Android cart orders

  runApp(
    // Rebuilt when the API adds/removes languages.
    ValueListenableBuilder<List<Locale>>(
      valueListenable: AppLanguages.supportedLocales,
      builder: (_, locales, _) => EasyLocalization(
        supportedLocales: locales,
        // Translations come from `GET /public/translations` (cached on
        // device), not from the bundled assets/translations/*.json files.
        path: ApiConstants.getTranslations,
        assetLoader: const ApiTranslationsLoader(),
        // Null on first launch → device language, else the fallback.
        startLocale: startLocale,
        fallbackLocale: const Locale(AppLanguages.defaultCode),
        child: const MyApp(),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static Locale? _lastLocale;

  /// Rebuilds every widget so all screens already in the tree (other tabs,
  /// routes below the current one) re-run their `.tr()` calls.
  static void _rebuildAll() {
    void rebuild(Element el) {
      el.markNeedsBuild();
      el.visitChildren(rebuild);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilt whenever the locale changes, so the API's Accept-Language
    // header always matches the app language (incl. the one restored on launch).
    final locale = context.locale;
    lang = locale.languageCode;

    // `.tr()` reads easy_localization's global dictionary, which is only
    // swapped once MaterialApp's Localizations finishes loading — after
    // screens depending on `context.locale` have already rebuilt with the
    // old language. Swap it now (this delegate's load runs synchronously
    // once the translations are loaded), before any descendant rebuilds.
    context.localizationDelegates.first.load(locale);
    if (_lastLocale != null && _lastLocale != locale) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
    }
    _lastLocale = locale;

    return ValueListenableBuilder<List<Locale>>(
      valueListenable: AppLanguages.supportedLocales,
      builder: (context, locales, _) => MaterialApp(
        title: 'Albayan',
        debugShowCheckedModeBanner: false,

        navigatorKey: AppNavigator.navigatorKey,

        localizationsDelegates: context.localizationDelegates,
        supportedLocales: locales,
        locale: context.locale,

        // Reading direction from the API (`rtl`/`ltr`) so new languages
        // lay out correctly without hardcoding codes.
        builder: (context, child) {
          final direction = AppLanguages.directionOf(lang);
          return direction == null
              ? child!
              : Directionality(textDirection: direction, child: child!);
        },

        theme: ThemeData(
          fontFamily: 'Rubik',
          scaffoldBackgroundColor: AppColors.background,
          appBarTheme: const AppBarTheme(
            backgroundColor: AppColors.background,
            // Material 3 tints the bar grey once content scrolls under it.
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
          ),
        ),

        home: const SplashScreen(),
      ),
    );
  }
}

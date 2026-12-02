// ============================================
// FILE: lib/utils/localization/app_languages.dart
// ============================================

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../fatures/onboarding/data/language_model.dart';
import '../../fatures/onboarding/data/language_remote_datasource.dart';
import '../api_client.dart';
import '../shared_pref_helper.dart';

/// The languages the app can switch to, driven by `GET /public/languages`
/// (so languages added from the Admin Panel work without an app release).
///
/// Starts from the last cached list (or `ar`/`en` on first launch), then
/// [refresh]/[register] update it; `main.dart` rebuilds `EasyLocalization`
/// and `MaterialApp` whenever [supportedLocales] changes.
class AppLanguages {
  AppLanguages._();

  static const String defaultCode = 'en';

  static const List<Map<String, String>> _builtIn = [
    {'code': 'ar', 'direction': 'rtl'},
    {'code': 'en', 'direction': 'ltr'},
  ];

  static final ValueNotifier<List<Locale>> supportedLocales = ValueNotifier(
    const [Locale('ar'), Locale('en')],
  );

  static final Map<String, String> _directions = {};

  /// Loads the cached list. Call after `SharedPrefHelper.init`.
  static void init() {
    _apply(SharedPrefHelper.getCachedLanguages() ?? _builtIn);
  }

  /// Text direction from the API's `direction` field, or `null` if unknown
  /// (Flutter then derives it from the locale).
  static TextDirection? directionOf(String code) => switch (_directions[code]) {
    'rtl' => TextDirection.rtl,
    'ltr' => TextDirection.ltr,
    _ => null,
  };

  static bool isSupported(String code) =>
      supportedLocales.value.any((l) => l.languageCode == code);

  /// Fetches the active languages in the background; errors are ignored
  /// (the cached list stays in use).
  static Future<void> refresh() async {
    try {
      final languages = await LanguageRemoteDataSource(
        ApiService(),
      ).getLanguages();
      await register(languages);
    } catch (_) {}
  }

  /// Makes [languages] (an unfiltered `/public/languages` result) the
  /// supported set and caches it for the next launch.
  static Future<void> register(List<LanguageModel> languages) async {
    if (languages.isEmpty) return;
    final sorted = [...languages]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final list = [
      for (final l in sorted) {'code': l.code, 'direction': l.direction},
    ];
    _apply(list);
    await SharedPrefHelper.saveCachedLanguages(list);
  }

  static void _apply(List<Map<String, String>> languages) {
    final locales = <Locale>[];
    for (final l in languages) {
      final code = l['code'];
      if (code == null || code.isEmpty) continue;
      final locale = Locale(code);
      // Material/Cupertino widgets need built-in localizations for the
      // locale, otherwise they throw — skip languages Flutter can't render.
      if (!GlobalMaterialLocalizations.delegate.isSupported(locale)) continue;
      if (locales.contains(locale)) continue;
      locales.add(locale);
      _directions[code] = l['direction'] ?? '';
    }
    // The fallback language must always be present.
    if (!locales.contains(const Locale(defaultCode))) {
      locales.add(const Locale(defaultCode));
    }
    if (!listEquals(locales, supportedLocales.value)) {
      supportedLocales.value = List.unmodifiable(locales);
    }
  }
}

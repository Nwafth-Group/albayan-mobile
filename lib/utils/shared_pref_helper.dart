// ============================================
// FILE: lib/utils/shared_pref_helper.dart
// ============================================

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../fatures/auth/data/models/user_model.dart';
import 'constants.dart' show lang;

class SharedPrefHelper {
  static const String _tokenKey          = 'auth_token';
  static const String _lngKey            = 'lng';
  static const String _userKey           = 'user_data';
  static const String _isLoggedIn        = 'is_logged_in';
  static const String _hasLaunchedBefore = 'has_launched_before';

  static late SharedPreferences _prefs;

  static void init(SharedPreferences prefs) {
    _prefs = prefs;
  }

  // ── Token ─────────────────────────────────────────────────────
  static Future<void> saveToken(String token) async {
    await _prefs.setString(_tokenKey, token);
  }

  static Future<String?> getToken() async {
    return _prefs.getString(_tokenKey);
  }

  // ── Language ──────────────────────────────────────────────────
  /// Saves the chosen language and applies it to the API `Accept-Language`
  /// header right away, so requests made after switching use it.
  static Future<void> saveLng(String val) async {
    lang = val;
    await _prefs.setString(_lngKey, val);
  }

  static Future<String?> getLng() async {
    return _prefs.getString(_lngKey);
  }

  // ── App languages (from /public/languages) ────────────────────
  static const String _languagesKey = 'app_languages';

  /// Cached `[{code, direction}]` list of the active languages, so new
  /// languages added from the Admin Panel are known on the next launch.
  static List<Map<String, String>>? getCachedLanguages() {
    try {
      final raw = _prefs.getString(_languagesKey);
      if (raw == null) return null;
      return (jsonDecode(raw) as List)
          .map((e) => (e as Map).map((k, v) => MapEntry('$k', '$v')))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveCachedLanguages(
    List<Map<String, String>> languages,
  ) async {
    await _prefs.setString(_languagesKey, jsonEncode(languages));
  }

  // ── UI translations (from /public/translations) ───────────────
  static String _translationsKey(String code) => 'translations_mobile_$code';
  static String _translationsEtagKey(String code) =>
      'translations_mobile_${code}_etag';

  static Map<String, dynamic>? getCachedTranslations(String code) {
    try {
      final raw = _prefs.getString(_translationsKey(code));
      if (raw == null) return null;
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static String? getTranslationsEtag(String code) =>
      _prefs.getString(_translationsEtagKey(code));

  static Future<void> saveCachedTranslations(
    String code,
    Map<String, dynamic> translations, {
    String? etag,
  }) async {
    await _prefs.setString(_translationsKey(code), jsonEncode(translations));
    if (etag != null && etag.isNotEmpty) {
      await _prefs.setString(_translationsEtagKey(code), etag);
    } else {
      await _prefs.remove(_translationsEtagKey(code));
    }
  }

  // ── User ──────────────────────────────────────────────────────
  static Future<void> saveUser(UserModel user) async {
    await _prefs.setString(_userKey, jsonEncode(user.toJson()));
    await _prefs.setBool(_isLoggedIn, true);
  }

  static UserModel? getUser() {
    final data = _prefs.getString(_userKey);
    if (data == null) return null;
    try {
      return UserModel.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ── Auth state ────────────────────────────────────────────────
  static bool isLoggedIn() {
    return _prefs.getBool(_isLoggedIn) ?? false;
  }

  // ── First launch ──────────────────────────────────────────────
  static bool hasLaunchedBefore() {
    return _prefs.getBool(_hasLaunchedBefore) ?? false;
  }

  static Future<void> setLaunchedBefore() async {
    await _prefs.setBool(_hasLaunchedBefore, true);
  }

  // ── Store order payments (App Store / Google Play) ─────────────
  // The pending `apple_iap` / `google_play_iap` order each price-tier
  // product is paying, so a purchase re-delivered after a crash/kill can
  // still be matched to its order (StoreKit's appAccountToken and Play's
  // obfuscatedAccountId normally carry it too).
  static const String _pendingAppleOrdersKey = 'pending_apple_orders';

  static Map<String, String> _pendingAppleOrders() {
    try {
      final raw = _prefs.getString(_pendingAppleOrdersKey);
      if (raw == null) return {};
      return (jsonDecode(raw) as Map).map(
        (k, v) => MapEntry(k.toString(), v.toString()),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<void> savePendingStoreOrder(
    String productId,
    String orderId,
  ) async {
    final map = _pendingAppleOrders()..[productId] = orderId;
    await _prefs.setString(_pendingAppleOrdersKey, jsonEncode(map));
  }

  static String? getPendingStoreOrder(String productId) =>
      _pendingAppleOrders()[productId];

  static Future<void> clearPendingStoreOrder(String productId) async {
    final map = _pendingAppleOrders()..remove(productId);
    await _prefs.setString(_pendingAppleOrdersKey, jsonEncode(map));
  }

  // ── Clear ─────────────────────────────────────────────────────
  static Future<void> clearAll() async {
    await _prefs.clear();
  }

  static Future<void> logout() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_userKey);
    await _prefs.setBool(_isLoggedIn, false);
  }
}
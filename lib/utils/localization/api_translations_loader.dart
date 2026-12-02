// ============================================
// FILE: lib/utils/localization/api_translations_loader.dart
// ============================================

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import '../shared_pref_helper.dart';

/// Loads the app's UI translations from the backend
/// (`GET /public/translations?scope=mobile&locale=<code>`) instead of the
/// bundled `assets/translations/*.json` files.
///
/// - A dictionary cached on the device is returned immediately, and a
///   background request (with `If-None-Match`) refreshes the cache, so
///   wording fixes made in the Admin Panel show from the next load.
/// - With no cache yet (first launch / new language) the request is awaited.
/// - If that fails too, an empty map is returned (keys show as-is) rather
///   than crashing the app.
///
/// Uses its own plain [Dio] instead of `ApiService`: no auth is needed, and
/// `ApiService`'s logging would dump the whole ~600-key dictionary.
class ApiTranslationsLoader extends AssetLoader {
  const ApiTranslationsLoader();

  static const String scope = 'mobile';

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Accept': 'application/json'},
      // 304 Not Modified is a valid answer to `If-None-Match`.
      validateStatus: (s) => s != null && (s == 304 || (s >= 200 && s < 300)),
    ),
  );

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final code = locale.languageCode;
    final cached = SharedPrefHelper.getCachedTranslations(code);

    if (cached != null && cached.isNotEmpty) {
      unawaited(fetch(code, etag: SharedPrefHelper.getTranslationsEtag(code)));
      return cached;
    }

    return await fetch(code) ?? <String, dynamic>{};
  }

  /// Downloads [code]'s dictionary and caches it. Returns `null` when the
  /// request fails or the server answers 304 (cache already up to date).
  static Future<Map<String, dynamic>?> fetch(
    String code, {
    String? etag,
  }) async {
    try {
      final response = await _dio.get(
        ApiConstants.getTranslations,
        queryParameters: {'scope': scope, 'locale': code},
        options: Options(
          headers: {
            'Accept-Language': code,
            if (etag != null && etag.isNotEmpty) 'If-None-Match': etag,
          },
        ),
      );

      if (response.statusCode == 304) return null;

      final translations = _parse(response.data);
      if (translations == null || translations.isEmpty) return null;

      await SharedPrefHelper.saveCachedTranslations(
        code,
        translations,
        etag: response.headers.value('etag'),
      );
      developer.log(
        '🌐 translations "$code" updated (${translations.length} keys)',
        name: 'I18N',
      );
      return translations;
    } catch (e) {
      developer.log('🌐 translations "$code" failed: $e', name: 'I18N');
      return null;
    }
  }

  /// The endpoint returns the flat `{key: value}` dictionary; also accepts
  /// it wrapped in the usual `{success, data: {...}}` envelope.
  static Map<String, dynamic>? _parse(Object? data) {
    if (data is String) {
      if (data.trim().isEmpty) return null;
      data = jsonDecode(data);
    }
    if (data is! Map) return null;
    final inner = data['data'];
    if (data.containsKey('success') && inner is Map) data = inner;
    return Map<String, dynamic>.from(data);
  }
}

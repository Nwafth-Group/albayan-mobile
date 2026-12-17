// ============================================
// FILE: lib/utils/api_client.dart
// ============================================

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'dart:developer' as developer;

import '../fatures/auth/screens/login_screen.dart';
import '../utils/constants.dart';
import '../utils/shared_pref_helper.dart';
import 'app_navigator.dart';
import 'google_auth_helper.dart';
import 'helpers.dart';

class ApiService {
  late final Dio _dio;
  Dio get dio => _dio;

  /// Guards against simultaneous unauthenticated responses triggering
  /// repeated logout and navigation.
  static bool _handlingUnauthenticated = false;

  /// Clear the session and return to login when any API reports an
  /// unauthenticated request, including when the user is in guest mode.
  static Future<void> _handleUnauthenticated() async {
    if (_handlingUnauthenticated) return;
    _handlingUnauthenticated = true;
    developer.log(
      '🚪 unauthenticated API response — returning to login',
      name: 'API',
    );
    try {
      try {
        await SharedPrefHelper.logout();
      } catch (error, stackTrace) {
        developer.log(
          'Failed to clear the local session after an unauthenticated response',
          name: 'API',
          error: error,
          stackTrace: stackTrace,
        );
      }
      try {
        await GoogleAuthHelper.signOut();
      } catch (error, stackTrace) {
        developer.log(
          'Failed to sign out of Google after an unauthenticated response',
          name: 'API',
          error: error,
          stackTrace: stackTrace,
        );
      }
    } finally {
      try {
        AppNavigator.showErrorSnackBar(AppStrings.sessionExpired.tr());
        AppNavigator.pushAndRemoveUntil(const LoginScreen());
      } finally {
        _handlingUnauthenticated = false;
      }
    }
  }

  static bool _isUnauthenticatedError(DioException error) {
    if (error.response?.statusCode == 401) return true;
    final data = error.response?.data;
    final message = data is Map
        ? data['message']?.toString()
        : data?.toString();
    return message?.toLowerCase().contains('unauthenticated') ?? false;
  }

  ApiService() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Read per request (not baked into BaseOptions) so a language
          // change applies to services that already exist.
          options.headers['Accept-Language'] = lang;

          // ── Inject token from SharedPrefs (async, safe) ──────
          final token = await SharedPrefHelper.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }

          developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
          developer.log('📤 REQUEST', name: 'API');
          developer.log('URL: ${options.baseUrl}${options.path}', name: 'API');
          developer.log('Method: ${options.method}', name: 'API');
          developer.log('Accept-Language: $lang', name: 'API');
          if (options.queryParameters.isNotEmpty) {
            developer.log('Params: ${options.queryParameters}', name: 'API');
          }
          if (options.data != null) {
            developer.log('Body: ${options.data}', name: 'API');
          }
          developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

          return handler.next(options);
        },
        onResponse: (response, handler) {
          developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
          developer.log('📥 RESPONSE', name: 'API');
          developer.log(
            'URL: ${response.requestOptions.baseUrl}${response.requestOptions.path}',
            name: 'API',
          );
          developer.log('Status: ${response.statusCode}', name: 'API');
          developer.log('Data: ${response.data}', name: 'API');
          developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
          return handler.next(response);
        },
        onError: (error, handler) async {
          developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
          developer.log('❌ ERROR', name: 'API');
          developer.log(
            'URL: ${error.requestOptions.baseUrl}${error.requestOptions.path}',
            name: 'API',
          );
          developer.log('Status: ${error.response?.statusCode}', name: 'API');
          developer.log('Message: ${error.message}', name: 'API');
          if (error.response?.data != null) {
            developer.log('Response: ${error.response?.data}', name: 'API');
          }
          developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

          if (_isUnauthenticatedError(error)) {
            try {
              await _handleUnauthenticated();
            } finally {
              handler.next(error);
            }
            return;
          }
          return handler.next(error);
        },
      ),
    );
  }

  // ── GET ───────────────────────────────────────────────────────
  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? data,
  }) async {
    try {
      final response = await _dio.get(
        endpoint,
        queryParameters: queryParameters,
        data: data,
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ── POST ──────────────────────────────────────────────────────
  Future<Map<String, dynamic>> post(String endpoint, {dynamic data}) async {
    try {
      final response = await _dio.post(endpoint, data: data);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      final isUnauthenticated = _isUnauthenticatedError(e);
      final message = _handleError(e);
      if (!isUnauthenticated) Helpers.showError(message);
      throw message;
    }
  }

  // ── PUT ───────────────────────────────────────────────────────
  Future<Map<String, dynamic>> put(String endpoint, {dynamic data}) async {
    try {
      final response = await _dio.put(endpoint, data: data);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      final isUnauthenticated = _isUnauthenticatedError(e);
      final message = _handleError(e);
      if (!isUnauthenticated) Helpers.showError(message);
      throw message;
    }
  }

  // ── PATCH ─────────────────────────────────────────────────────
  Future<Map<String, dynamic>> patch(String endpoint, {dynamic data}) async {
    try {
      final response = await _dio.patch(endpoint, data: data);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ── DELETE ────────────────────────────────────────────────────
  Future<Map<String, dynamic>> delete(String endpoint) async {
    try {
      final response = await _dio.delete(endpoint);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ── MULTIPART POST ────────────────────────────────────────────
  Future<Response> postMultipart(
    String endpoint, {
    required FormData data,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      return await _dio.post(
        endpoint,
        data: data,
        onSendProgress: onSendProgress,
        options: Options(headers: {'Content-Type': 'multipart/form-data'}),
      );
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ── Error handler ─────────────────────────────────────────────

  /// A backend translation key (e.g. `messages.cart.foo_bar`) that came
  /// back untranslated: dotted snake_case with no spaces.
  static final RegExp _rawKeyPattern = RegExp(
    r'^[a-z0-9_]+(\.[a-z0-9_]+)+$',
  );

  /// Server keys the app has its own translated text for.
  static const Map<String, String> _knownServerKeys = {
    'messages.cart.mobile_app_payment_required':
        AppStrings.mobileAppPaymentRequired,
  };

  /// Never shows a raw translation key to the user: maps known keys to the
  /// app's own strings and anything else to a generic message.
  static String _readableServerMessage(String message) {
    final trimmed = message.trim();
    if (!_rawKeyPattern.hasMatch(trimmed)) return message;
    developer.log('Untranslated server message: $trimmed', name: 'API');
    final known = _knownServerKeys[trimmed];
    return (known ?? AppStrings.somethingWentWrong).tr();
  }

  String _handleError(DioException error) {
    if (_isUnauthenticatedError(error)) {
      return AppStrings.sessionExpired.tr();
    }

    if (error.response != null) {
      // A server failure's message is internal (it can hold SQL, hosts and
      // stack details) — never show it.
      if ((error.response?.statusCode ?? 0) >= 500) {
        return AppStrings.somethingWentWrong.tr();
      }

      final data = error.response?.data;

      // Show field-level validation errors from `params`
      if (data is Map && data['params'] is Map) {
        (data['params'] as Map).forEach((_, val) {
          Helpers.showError(_readableServerMessage(val.toString()));
        });
      }

      // The backend's `message` is already localized (Accept-Language).
      // Dio's own `error.message` is a technical English paragraph, so it's
      // never shown — a translated generic message is used instead.
      final message = data is Map ? data['message']?.toString() : null;
      return (message != null && message.trim().isNotEmpty)
          ? _readableServerMessage(message)
          : AppStrings.somethingWentWrong.tr();
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return AppStrings.errorConnectionTimeout.tr();
      case DioExceptionType.receiveTimeout:
        return AppStrings.errorServerTimeout.tr();
      case DioExceptionType.connectionError:
        return AppStrings.errorNoInternet.tr();
      default:
        return AppStrings.errorUnexpected.tr();
    }
  }
}

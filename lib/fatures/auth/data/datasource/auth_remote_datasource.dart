// ============================================
// FILE: lib/features/auth/data/datasources/auth_remote_datasource.dart
// ============================================

import 'dart:io';

import 'package:dio/dio.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/constants.dart';
import '../models/country_model.dart';

class AuthRemoteDataSource {
  final ApiService _api;

  AuthRemoteDataSource(this._api);

  // ── Get Countries ─────────────────────────────────────────────
  Future<List<CountryModel>> getCountries({String search = ''}) async {
    final response = await _api.get(
      ApiConstants.getCountries,
      queryParameters: {'search': search},
    );

    // `{items: [...]}` today; accept a bare list too (as /languages became).
    final data = response['data'];
    final items = data is List
        ? data
        : (data is Map ? data['items'] : null) is List
        ? data['items'] as List
        : const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(CountryModel.fromJson)
        .toList();
  }

  // ── Login (Email) ─────────────────────────────────────────────
  Future<Map<String, dynamic>> loginWithEmail({
    required String email,
    required String password,
  }) async {
    return _api.post(ApiConstants.login, data: {
      'email':    email,
      'password': password,
    });
  }

  // ── Login (Mobile) ────────────────────────────────────────────
  Future<Map<String, dynamic>> loginWithMobile({
    required String mobileNumber,
  }) async {
    return _api.post(ApiConstants.login, data: {
      'mobile_number': mobileNumber,
    });
  }

  // ── Register ──────────────────────────────────────────────────
  Future<Map<String, dynamic>> register({
    required String firstName,
    required String lastName,
    String? email,
    String? mobileNumber,
    required String countryId,
    required bool termsAccepted,
    String defaultLanguage = 'en',
    String? password,
    String? passwordConfirmation,
  }) async {
    final body = <String, dynamic>{
      'first_name':     firstName,
      'last_name':      lastName,
      'country_id':     countryId,
      'terms_accepted': termsAccepted,
      'default_language': defaultLanguage,
    };

    if (email != null && email.isNotEmpty) {
      body['email']                 = email;
      body['password']              = password;
      body['password_confirmation'] = passwordConfirmation;
    }

    if (mobileNumber != null && mobileNumber.isNotEmpty) {
      body['mobile_number'] = mobileNumber;
    }

    return _api.post(ApiConstants.register, data: body);
  }

  // ── Verify OTP ────────────────────────────────────────────────
  Future<Map<String, dynamic>> verifyOtp({
    String? email,
    String? mobileNumber,
    required String otpCode,
  }) async {
    final body = <String, dynamic>{'otp_code': otpCode};
    if (email != null && email.isNotEmpty) body['email'] = email;
    if (mobileNumber != null && mobileNumber.isNotEmpty) {
      body['mobile_number'] = mobileNumber;
    }
    return _api.post(ApiConstants.verifyOtp, data: body);
  }

  // ── Resend OTP ────────────────────────────────────────────────
  Future<Map<String, dynamic>> resendOtp({
    String? email,
    String? mobileNumber,
  }) async {
    final body = <String, dynamic>{};
    if (email != null && email.isNotEmpty) body['email'] = email;
    if (mobileNumber != null && mobileNumber.isNotEmpty) {
      body['mobile_number'] = mobileNumber;
    }
    return _api.post(ApiConstants.resendOtp, data: body);
  }

  // ── Forgot Password: Request OTP ────────────────────────────────
  Future<Map<String, dynamic>> forgotPassword({
    required String email,
  }) async {
    return _api.post(ApiConstants.forgotPassword, data: {
      'email': email,
    });
  }

  // ── Forgot Password: Verify OTP ─────────────────────────────────
  Future<Map<String, dynamic>> verifyForgotPasswordOtp({
    required String email,
    required String otpCode,
  }) async {
    return _api.post(ApiConstants.verifyForgotPasswordOtp, data: {
      'email':    email,
      'otp_code': otpCode,
    });
  }

  // ── Reset Password ───────────────────────────────────────────────
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String resetToken,
    required String password,
    required String passwordConfirmation,
  }) async {
    return _api.post(ApiConstants.resetPassword, data: {
      'email':                  email,
      'reset_token':            resetToken,
      'password':               password,
      'password_confirmation':  passwordConfirmation,
    });
  }

  // ── Login (Google) ────────────────────────────────────────────
  Future<Map<String, dynamic>> loginWithGoogle({
    required String idToken,
  }) async {
    return _api.post(ApiConstants.googleAuth, data: {
      'id_token': idToken,
    });
  }

  // ── Login (Apple) ─────────────────────────────────────────────
  /// [firstName]/[lastName] are only available on the user's first Apple
  /// sign-in (Apple never sends them again), so they're optional.
  Future<Map<String, dynamic>> loginWithApple({
    required String idToken,
    String? firstName,
    String? lastName,
  }) async {
    return _api.post(ApiConstants.appleAuth, data: {
      'id_token': idToken,
      if (firstName != null) 'first_name': firstName,
      if (lastName != null) 'last_name': lastName,
    });
  }

  // ── Get Profile ───────────────────────────────────────────────
  Future<Map<String, dynamic>> getProfile() async {
    return _api.get(ApiConstants.profile);
  }

  // ── Update Profile ────────────────────────────────────────────
  Future<Map<String, dynamic>> updateProfile({
    required String firstName,
    required String lastName,
    required String email,
    required String mobileNumber,
    String? countryId,
    File? image,
  }) async {
    final data = FormData.fromMap({
      'first_name':    firstName,
      'last_name':     lastName,
      'email':         email,
      'mobile_number': mobileNumber,
      if (countryId != null) 'country_id': countryId,
      if (image != null)
        'files': [
          await MultipartFile.fromFile(
            image.path,
            filename: image.path.split(Platform.pathSeparator).last,
          ),
        ],
    });
    return _api.post(ApiConstants.profile, data: data);
  }

  // ── Verify Profile Email (after an email change) ──────────────
  Future<Map<String, dynamic>> verifyProfileEmail({
    required String otpCode,
  }) async {
    return _api.post(ApiConstants.verifyProfileEmail, data: {
      'otp_code': otpCode,
    });
  }

  // ── Resend Profile Email OTP ──────────────────────────────────
  Future<Map<String, dynamic>> resendProfileEmailOtp() async {
    return _api.post(ApiConstants.resendProfileEmailOtp);
  }

  // ── Change Password ───────────────────────────────────────────
  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
    required String newPasswordConfirmation,
  }) async {
    return _api.post(ApiConstants.changePassword, data: {
      'current_password':          currentPassword,
      'new_password':              newPassword,
      'new_password_confirmation': newPasswordConfirmation,
    });
  }

  // ── Logout ────────────────────────────────────────────────────
  Future<void> logout() async {
    await _api.post(ApiConstants.logout);
  }
}
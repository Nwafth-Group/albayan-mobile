
// ============================================
// FILE: lib/fatures/language/data/datasource/language_remote_datasource.dart
// ============================================

import 'package:albayan/fatures/onboarding/data/language_model.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/constants.dart';

class LanguageRemoteDataSource {
  final ApiService _api;

  LanguageRemoteDataSource(this._api);

  Future<List<LanguageModel>> getLanguages({String search = ''}) async {
    final response = await _api.get(
      ApiConstants.getLanguages,
      queryParameters: {'search': search},
    );
    // `data` is a bare list; older API builds wrapped it as `{items: [...]}`.
    final data = response['data'];
    final items = data is List
        ? data
        : (data is Map ? data['items'] as List<dynamic>? : null) ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(LanguageModel.fromJson)
        .toList();
  }

  /// Saves a logged-in user's language on the backend (localized emails,
  /// notifications, …). `language` must be an active `/public/languages` code.
  Future<void> updateProfileLanguage(String language) async {
    await _api.post(
      ApiConstants.updateProfileLanguage,
      data: {'language': language},
    );
  }
}


// ============================================
// FILE: lib/fatures/language/cubit/language_cubit.dart
// ============================================

import 'package:albayan/fatures/onboarding/data/language_model.dart';
import 'package:albayan/fatures/onboarding/data/language_remote_datasource.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../utils/localization/app_languages.dart';
import 'language_state.dart';
import '../../../../utils/safe_emit.dart';

class LanguageCubit extends Cubit<LanguageState>
    with SafeEmitMixin<LanguageState> {
  final LanguageRemoteDataSource _dataSource;

  LanguageCubit(this._dataSource) : super(const LanguageInitial());

  Future<void> fetchLanguages({String search = ''}) async {
    emit(const LanguageLoading());
    try {
      final languages = await _dataSource.getLanguages(search: search);
      // Keep the app's supported languages in sync with the API.
      if (search.isEmpty) AppLanguages.register(languages);

      // Pre-select English by default
      LanguageModel? defaultLang;
      for (final l in languages) {
        if (l.code == 'en') defaultLang = l;
      }
      defaultLang ??= languages.isNotEmpty ? languages.first : null;

      emit(LanguageLoaded(languages: languages, selected: defaultLang));
    } catch (e) {
      emit(LanguageError(e.toString()));
    }
  }

  void selectLanguage(LanguageModel language) {
    final current = state;
    if (current is LanguageLoaded) {
      emit(current.copyWith(selected: language));
    }
  }
}
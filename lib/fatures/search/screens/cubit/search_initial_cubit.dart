
// ============================================
// FILE: lib/fatures/search/screens/cubit/search_initial_cubit.dart
// ============================================

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../favorites/data/favorites_sync.dart';
import '../../../favorites/data/models/favorite_item_model.dart';
import '../../data/datasource/search_remote_data_source.dart';
import '../../data/models/search_initial_model.dart';
import '../../../../utils/safe_emit.dart';

part 'search_initial_state.dart';

class SearchInitialCubit extends Cubit<SearchInitialState>
    with SafeEmitMixin<SearchInitialState> {
  final SearchRemoteDataSource dataSource;

  SearchInitialCubit(this.dataSource) : super(const SearchInitialState());

  /// First load shows the spinner; later reloads (pull-to-refresh, returning
  /// from results) keep the current content visible and swap it when the
  /// response lands. A failed reload never wipes content that is on screen.
  Future<void> load() async {
    final hasContent = state.status == SearchInitialStatus.success;
    if (!hasContent) {
      emit(state.copyWith(status: SearchInitialStatus.loading, error: null));
    }
    try {
      final data = await dataSource.getInitial();
      emit(state.copyWith(
        status: SearchInitialStatus.success,
        data: data,
        error: null,
      ));
    } catch (e) {
      if (!hasContent) {
        emit(state.copyWith(
          status: SearchInitialStatus.failure,
          error: e.toString(),
        ));
      }
    }
  }

  /// Heart on a discovery article — optimistic, settles on the server's
  /// answer (guests get the login prompt).
  Future<void> toggleFavorite(String articleId) async {
    final article = state.data.discoveryArticles
        .where((a) => a.id == articleId)
        .firstOrNull;
    if (article == null) return;
    await FavoritesSync.toggleOptimistic(
      type: FavoriteType.article,
      id: articleId,
      current: article.isFavorite,
      apply: (isFavorite) => _setFavorite(articleId, isFavorite),
    );
  }

  void _setFavorite(String articleId, bool isFavorite) {
    if (isClosed) return;
    emit(state.copyWith(
      data: SearchInitialModel(
        recentSearches: state.data.recentSearches,
        trendingKeywords: state.data.trendingKeywords,
        discoveryArticles: [
          for (final a in state.data.discoveryArticles)
            a.id == articleId ? a.copyWith(isFavorite: isFavorite) : a,
        ],
      ),
    ));
  }

  /// Local-only removal — no delete-recent-search endpoint is available yet.
  void removeRecentSearch(String id) {
    final updated =
        state.data.recentSearches.where((r) => r.id != id).toList();
    emit(state.copyWith(
      data: SearchInitialModel(
        recentSearches: updated,
        trendingKeywords: state.data.trendingKeywords,
        discoveryArticles: state.data.discoveryArticles,
      ),
    ));
  }
}

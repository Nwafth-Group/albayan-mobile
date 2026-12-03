// ============================================
// FILE: lib/fatures/articles/screens/article_screen.dart
// ============================================

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../utils/api_client.dart';
import '../../../utils/constants.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/custom_button.dart';
import '../../../utils/share_helper.dart';
import '../../../widgets/detail_hero.dart';
import '../../../widgets/detail_tabs.dart';
import '../../../widgets/custom_app_bar.dart';
import '../../../widgets/empty_state_widget.dart';
import '../../../widgets/web_view_screen.dart';
import '../../cart/data/models/cart_item_model.dart';
import '../../cart/utils/add_to_cart_mixin.dart';
import '../../library/utils/add_to_library_mixin.dart';
import '../data/datasource/articles_remote_data_source.dart';
import 'cubit/article_cubit.dart';
import 'widgets/about_article_tab.dart';
import 'widgets/article_info_bar.dart';
import 'widgets/rate_experience_sheet.dart';
import 'widgets/reviews_tab.dart';
import 'widgets/similar_tab.dart';
import '../data/models/article_model.dart';

class ArticleScreen extends StatelessWidget {
  final String articleId;
  const ArticleScreen({super.key, required this.articleId});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ArticleCubit(
        ArticlesRemoteDataSourceImpl(ApiService()),
        articleId: articleId,
      )..load(),
      child: const _ArticleView(),
    );
  }
}

class _ArticleView extends StatefulWidget {
  const _ArticleView();

  @override
  State<_ArticleView> createState() => _ArticleViewState();
}

class _ArticleViewState extends State<_ArticleView>
    with
        SingleTickerProviderStateMixin,
        AddToCartStateMixin,
        AddToLibraryStateMixin {
  /// Height of the cream sheet's rounded top that overlaps the hero.
  static const _sheetRadius = 28.0;

  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openRating() async {
    final cubit = context.read<ArticleCubit>();
    final result = await showRateExperienceSheet(context);
    if (result == null) return;
    final ok = await cubit.submitRating(
      rating: result.rating,
      comment: result.comment,
    );
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccess(context, AppStrings.feedbackSent.tr());
    } else {
      Helpers.showError(AppStrings.somethingWentWrong.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardColor,
      body: BlocBuilder<ArticleCubit, ArticleState>(
        builder: (context, state) {
          if (state.status == ArticleStatus.loading && state.article == null) {
            return const _StatusScaffold(
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            );
          }
          if (state.status == ArticleStatus.failure && state.article == null) {
            return _StatusScaffold(
              child: EmptyStateWidget(
                icon: Icons.wifi_off_rounded,
                message: AppStrings.somethingWentWrong.tr(),
                message2: state.error,
                actionText: AppStrings.retry.tr(),
                onAction: () => context.read<ArticleCubit>().load(),
              ),
            );
          }

          final article = state.article!;
          return NestedScrollView(
            headerSliverBuilder: (context, _) => [
              _buildHeader(context, state),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: AppDimensions.paddingxSmall,
                    bottom: AppDimensions.paddingLarge,
                  ),
                  child: ArticleInfoBar(article: article),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabsDelegate(
                  selectedIndex: _tabController.index,
                  child: DetailTabs(
                    labels: [
                      AppStrings.aboutArticle.tr(),
                      AppStrings.reviews.tr(),
                      AppStrings.similarArticle.tr(),
                    ],
                    selectedIndex: _tabController.index,
                    onChanged: _tabController.animateTo,
                  ),
                ),
              ),
            ],
            body: TabBarView(
              controller: _tabController,
              children: [
                AboutArticleTab(article: article),
                ReviewsTab(
                  article: article,
                  comments: state.comments,
                  loadingMore: state.commentsStatus == ListStatus.loadingMore,
                  onLoadMore: () =>
                      context.read<ArticleCubit>().loadMoreComments(),
                ),
                SimilarTab(
                  items: state.similar,
                  loadingMore: state.similarStatus == ListStatus.loadingMore,
                  onLoadMore: () =>
                      context.read<ArticleCubit>().loadMoreSimilar(),
                  onItemTap: (a) => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ArticleScreen(articleId: a.id),
                    ),
                  ),
                  onCartTap: (a) =>
                      addToCart(type: CartItemType.article, id: a.id),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: _buildBottomBar(context),
    );
  }

  /// Title, author, corner, issue, price and the summary.
  void _shareArticle(BuildContext buttonContext, ArticleModel article) {
    String? nonEmpty(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();

    final text = nonEmpty(article.summary) ?? nonEmpty(article.subtitle);
    final summary = (text != null && text.length > 300)
        ? '${text.substring(0, 300).trimRight()}…'
        : text;
    final author = nonEmpty(article.author?.name);
    final corner = nonEmpty(article.corner?.name);
    final price = article.isFree
        ? AppStrings.free.tr()
        : '${article.effectivePrice.toStringAsFixed(2)} '
              '${AppStrings.currencySar.tr()}';

    final lines = [
      '📰 ${article.title}',
      if (author != null) '${AppStrings.author.tr()}: $author',
      if (corner != null) corner,
      if (article.issueNumber > 0)
        AppStrings.issueLabel.tr(
          namedArgs: {'number': '${article.issueNumber}'},
        ),
      '${AppStrings.price.tr()}: $price',
      if (summary != null) ...['', summary],
    ];
    ShareHelper.share(
      lines.join('\n'),
      subject: article.title,
      context: buttonContext,
    );
  }

  // ---- Header: blurred-cover hero, with the sheet's rounded top ----
  Widget _buildHeader(BuildContext context, ArticleState state) {
    final article = state.article!;
    final media = MediaQuery.of(context);
    // Same share of the screen as the issue details hero.
    final heroHeight = media.size.height * 0.5;

    return SliverAppBar(
      pinned: true,
      expandedHeight: heroHeight - media.padding.top,
      backgroundColor: const Color(0xFF2A2A2A),
      foregroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.adaptive.arrow_back, color: Colors.white),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      titleSpacing: 0,
      title: Text(
        AppStrings.article.tr(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w500,
        ),
      ),
      centerTitle: false,
      actions: [
        DetailCircleAction(
          asset: AppImages.openBook,
          isLoading: isAddingToLibrary,
          isActive: isInLibrary(
            type: LibraryItemType.article,
            id: article.id,
            owned: article.isOwned,
          ),
          onTap: () async {
            if (article.isFree) {
              final added = await addFreeToLibrary(
                type: LibraryItemType.article,
                id: article.id,
                alreadyInLibrary: article.isOwned,
              );
              if (!added || !context.mounted) return;
              context.read<ArticleCubit>().markInLibrary();
            }
            final url = article.url;
            if (url == null || url.isEmpty) {
              Helpers.showError(AppStrings.somethingWentWrong.tr());
              return;
            }
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => WebViewScreen(url: url, title: article.title),
              ),
            );
          },
        ),
        const SizedBox(width: AppDimensions.paddingSmall),
        DetailFavoriteAction(
          isFavorite: article.isFavorite,
          onTap: () => context.read<ArticleCubit>().toggleFavorite(),
        ),
        const SizedBox(width: AppDimensions.paddingSmall),
        DetailShareAction(
          onTap: (buttonContext) => _shareArticle(buttonContext, article),
        ),
        const SizedBox(width: AppDimensions.paddingMedium),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            DetailHero(
              coverUrl: article.image,
              title: article.title,
              // The app bar above draws the back/title/actions row.
              topBar: null,
              bottomSpacing: _sheetRadius + AppDimensions.paddingMedium,
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: _sheetRadius,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.cardColor,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(_sheetRadius),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Bottom bar (switches by tab) ----
  /// Free article → "Read Now": add it to My Library (no checkout), then
  /// show its content (the first tab).
  Future<void> _readFree(ArticleModel article) async {
    final added = await addFreeToLibrary(
      type: LibraryItemType.article,
      id: article.id,
      alreadyInLibrary: article.isOwned,
    );
    if (!mounted) return;
    if (added) context.read<ArticleCubit>().markInLibrary();
    _tabController.animateTo(0);
  }

  /// Owned paid article → open its page in a WebView (articles are web
  /// content, not a PDF read through the reader service).
  void _openOwnedArticle(BuildContext context, ArticleModel article) {
    final url = article.url;
    if (url == null || url.isEmpty) {
      Helpers.showError(AppStrings.somethingWentWrong.tr());
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WebViewScreen(url: url, title: article.title),
      ),
    );
  }

  Widget? _buildBottomBar(BuildContext context) {
    final state = context.watch<ArticleCubit>().state;
    final article = state.article;
    if (article == null) return null;

    final isReviews = _tabController.index == 1;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.paddingMedium),
        child: isReviews
            ? (article.allowedRating
                  ? CustomButton(
                      text: AppStrings.addRating.tr(),
                      isLoading: state.submittingRating,
                      onPressed: _openRating,
                    )
                  : const SizedBox.shrink())
            : article.isFree
            ? SizedBox(
                width: double.infinity,
                child: CustomButton(
                  text: AppStrings.readNow.tr(),
                  isLoading: isAddingToLibrary,
                  onPressed: () => _readFree(article),
                ),
              )
            : article.isOwned
            ? SizedBox(
                width: double.infinity,
                child: CustomButton(
                  text: AppStrings.readNow.tr(),
                  onPressed: () => _openOwnedArticle(context, article),
                ),
              )
            : Row(
                children: [
                  Expanded(
                    child: CustomButton(
                      text: AppStrings.gift.tr(),
                      isOutlined: true,
                      textColor: AppColors.primary,
                      isLoading: isAddingGift,
                      onPressed: () => addGiftToCart(
                        type: CartItemType.article,
                        id: article.id,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimensions.paddingSmall),
                  Expanded(
                    flex: 2,
                    child: CustomButton(
                      text: article.isFree
                          ? AppStrings.addToCart.tr()
                          : '${AppStrings.addToCart.tr()} ${article.effectivePrice.toStringAsFixed(2)}${AppStrings.currencySar.tr()}',
                      isLoading: isAddingToCart,
                      onPressed: () =>
                          addToCart(type: CartItemType.article, id: article.id),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Pinned tab row for the NestedScrollView.
class _TabsDelegate extends SliverPersistentHeaderDelegate {
  final int selectedIndex;
  final Widget child;

  _TabsDelegate({required this.selectedIndex, required this.child});

  @override
  double get minExtent => 48;
  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return Container(
      color: AppColors.cardColor,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.paddingMedium,
      ),
      alignment: AlignmentDirectional.centerStart,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _TabsDelegate oldDelegate) =>
      oldDelegate.selectedIndex != selectedIndex || oldDelegate.child != child;
}

/// Shown while the details are loading or failed to load: the content header
/// (with its back button) isn't built yet, so give the user a way back.
class _StatusScaffold extends StatelessWidget {
  const _StatusScaffold({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardColor,
      appBar: const CustomAppBar(color: AppColors.textPrimary),
      body: SafeArea(top: false, child: child),
    );
  }
}

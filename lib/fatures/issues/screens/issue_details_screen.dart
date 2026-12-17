// ============================================
// FILE: lib/fatures/issues/screens/issue_details_screen.dart
// ============================================

import 'package:albayan/fatures/articles/screens/article_screen.dart';
import 'package:albayan/fatures/corners/screens/corner_screen.dart';
import 'package:albayan/utils/app_navigator.dart';
import 'package:albayan/widgets/index_article_tile.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../utils/api_client.dart';
import '../../../utils/constants.dart';
import '../../../utils/shared_pref_helper.dart';
import '../../../widgets/custom_app_bar.dart';
import '../../../widgets/custom_button.dart';
import '../../../utils/share_helper.dart';
import '../../../widgets/detail_hero.dart';
import '../../../widgets/detail_tabs.dart';
import '../../../widgets/empty_state_widget.dart';
import '../../../widgets/loading_widget.dart';
import '../../../widgets/promo_banner.dart';
import '../../cart/data/models/cart_item_model.dart';
import '../../cart/utils/add_to_cart_mixin.dart';
import '../../library/utils/add_to_library_mixin.dart';
import '../../settings/screens/subscriptions_screen.dart';
import '../data/datasource/issues_remote_data_source.dart';
import '../data/models/issue_detail_model.dart';
import 'cubit/issue_details_cubit.dart';

class IssueDetailsScreen extends StatelessWidget {
  final String issueId;

  const IssueDetailsScreen({super.key, required this.issueId});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final dataSource = IssuesRemoteDataSourceImpl(ApiService());
        return IssueDetailsCubit(dataSource, issueId: issueId)..load();
      },
      child: const _DetailsView(),
    );
  }
}

class _DetailsView extends StatefulWidget {
  const _DetailsView();

  @override
  State<_DetailsView> createState() => _DetailsViewState();
}

class _DetailsViewState extends State<_DetailsView>
    with AddToCartStateMixin, AddToLibraryStateMixin {
  int _tab = 0; // 0 = Short Word, 1 = Issue Index

  /// Free, bought or subscribed issue → add it to My Library (no checkout),
  /// then show its articles (the Issue Index tab).
  Future<void> _readFree(IssueDetailModel detail) async {
    if (isAddingToLibrary) return;
    final added = await addFreeToLibrary(
      type: LibraryItemType.issue,
      id: detail.id,
      alreadyInLibrary: detail.isInLibrary,
    );
    if (!mounted) return;
    if (added) context.read<IssueDetailsCubit>().markInLibrary();
    _openIssue(detail);
  }

  /// Header book icon on a readable issue → add to / remove from My Library.
  Future<void> _toggleLibrary(IssueDetailModel detail) async {
    final inLibrary = await toggleLibrary(
      type: LibraryItemType.issue,
      id: detail.id,
      inLibrary: detail.isInLibrary,
    );
    if (inLibrary != null && mounted) {
      context.read<IssueDetailsCubit>().setInLibrary(inLibrary);
    }
  }

  /// "Read Now": issues have no file of their own, so reading starts at the
  /// first article of the index (the reader moves on from there). The
  /// Issue Index tab is shown too, for when the reader comes back.
  void _openIssue(IssueDetailModel detail) {
    setState(() => _tab = 1);
    for (final item in detail.indexPreview) {
      final articleId = item.article?.id;
      if (articleId != null && articleId.isNotEmpty) {
        AppNavigator.push(ArticleScreen(articleId: articleId));
        return;
      }
    }
    AppNavigator.showSnackBar(AppStrings.noArticles.tr());
  }

  /// An index row → that article (or its corner if the row has no article).
  void _openIndexItem(IndexPreviewItem item) {
    final articleId = item.article?.id;
    final cornerId = item.corner?.id;
    if (articleId != null && articleId.isNotEmpty) {
      AppNavigator.push(ArticleScreen(articleId: articleId));
    } else if (cornerId != null && cornerId.isNotEmpty) {
      AppNavigator.push(CornerScreen(cornerId: cornerId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<IssueDetailsCubit, IssueDetailsState>(
      builder: (context, state) {
        switch (state.status) {
          case DetailsStatus.initial:
          case DetailsStatus.loading:
            return const LoadingWidget();

          case DetailsStatus.failure:
            return Scaffold(
              backgroundColor: AppColors.background,
              appBar: CustomAppBar(title: AppStrings.detailsPage.tr()),
              body: EmptyStateWidget(
                image: AppImages.noData,
                message: AppStrings.somethingWentWrong.tr(),
                message2: state.error ?? AppStrings.pleaseTryAgain.tr(),
                actionText: AppStrings.retry.tr(),
                onAction: () => context.read<IssueDetailsCubit>().load(),
              ),
            );

          case DetailsStatus.success:
            return Scaffold(
              backgroundColor: AppColors.background,
              body: _buildContent(context, state.detail!),
            );
        }
      },
    );
  }

  Widget _buildContent(BuildContext context, IssueDetailModel detail) {
    final size = MediaQuery.of(context).size;
    final heroHeight = size.height * 0.5;
    const overlap = 30.0;

    // SizedBox.expand forces the Stack to fill the body; otherwise the Stack
    // would collapse to the hero's height and the card would be ~30px tall.
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: DetailHero(
              coverUrl: detail.coverImage,
              title: detail.title,
              subtitle: _headerDate(context, detail),
              topBar: DetailTopBar(
                title: AppStrings.detailsPage.tr(),
                actions: [
                  DetailCircleAction(
                    asset: AppImages.taj, // crown / subscription
                    onTap: () => AppNavigator.push(const SubscriptionsScreen()),
                  ),
                  DetailCircleAction(
                    asset: AppImages.openBook, // read
                    isLoading: isAddingToLibrary,
                    isActive: isInLibrary(
                      type: LibraryItemType.issue,
                      id: detail.id,
                      owned: detail.isInLibrary,
                    ),
                    // Readable (free / bought / in library / subscriber) →
                    // toggle it in My Library; otherwise buy it first.
                    onTap: () => detail.isFree ||
                            detail.isOwned ||
                            SharedPrefHelper.getUser()?.haveSubscription == true
                        ? _toggleLibrary(detail)
                        : addToCart(type: CartItemType.issue, id: detail.id),
                  ),
                  DetailFavoriteAction(
                    isFavorite: detail.isFavorite,
                    onTap: () =>
                        context.read<IssueDetailsCubit>().toggleFavorite(),
                  ),
                  DetailShareAction(
                    onTap: (buttonContext) =>
                        _shareIssue(buttonContext, detail),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: heroHeight - overlap,
            left: 0,
            right: 0,
            bottom: 0,
            child: _card(context, detail),
          ),
        ],
      ),
    );
  }

  // ── Card ────────────────────────────────────────────────
  Widget _card(BuildContext context, IssueDetailModel detail) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        AppDimensions.paddingLarge,
        AppDimensions.paddingLarge,
        AppDimensions.paddingLarge,
        AppDimensions.paddingMedium + bottomInset,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailTabs(
            labels: [AppStrings.shortWord.tr(), AppStrings.issueIndex.tr()],
            selectedIndex: _tab,
            spacing: 36,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: AppDimensions.paddingMedium),
          Expanded(
            child: _tab == 0
                ? _shortWord(context, detail)
                : _issueIndex(context, detail),
          ),
          const SizedBox(height: AppDimensions.paddingMedium),
          _buttons(context, detail),
        ],
      ),
    );
  }

  // ── Short Word tab ──────────────────────────────────────
  Widget _shortWord(BuildContext context, IssueDetailModel detail) {
    final intro = detail.shortIntroduction;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdPromoBanner(
            padding: EdgeInsets.only(bottom: AppDimensions.paddingLarge),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  intro?.title ?? detail.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AppDimensions.paddingSmall),
              Text(
                AppStrings.editorialStaff.tr(),
                style: const TextStyle(
                  fontSize: AppDimensions.fontSizeSmall,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.paddingSmall),
          Text(
            intro?.summary ?? '',
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.75,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Issue Index tab ─────────────────────────────────────
  Widget _issueIndex(BuildContext context, IssueDetailModel detail) {
    if (detail.indexPreview.isEmpty) {
      return Center(
        child: Text(
          AppStrings.noArticles.tr(),
          style: const TextStyle(color: AppColors.textLight),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: detail.indexPreview.length,
      separatorBuilder: (_, __) =>
          const SizedBox(height: AppDimensions.paddingMedium),
      itemBuilder: (_, i) => IndexArticleTile(
        item: detail.indexPreview[i],
        onTap: () => _openIndexItem(detail.indexPreview[i]),
      ),
    );
  }

  // ── Buttons (shared) ────────────────────────────────────
  Widget _buttons(BuildContext context, IssueDetailModel detail) {
    // Free or already owned → just "Read Now"; nothing to buy or gift.
    if (detail.isFree || detail.isOwned) {
      return SizedBox(
        width: double.infinity,
        child: CustomButton(
          text: AppStrings.readNow.tr(),
          isLoading: isAddingToLibrary,
          // Free/owned issues still need adding to My Library (the API
          // reports free issues as owned without them being in it).
          onPressed: detail.isInLibrary
              ? () => _openIssue(detail)
              : () => _readFree(detail),
        ),
      );
    }

    final cartText = '${AppStrings.addToCart.tr()} '
        '${detail.price.toStringAsFixed(2)} ${AppStrings.currencySar.tr()}';

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 1,
              child: CustomButton(
                text: AppStrings.read.tr(),
                isOutlined: true,
                textColor: AppColors.primary,
                onPressed: () => _openIssue(detail),
              ),
            ),
            const SizedBox(width: AppDimensions.paddingSmall),
            Expanded(
              flex: 2,
              child: CustomButton(
                text: cartText,
                fontSize: AppDimensions.fontSizeMedium,
                isLoading: isAddingToCart,
                onPressed: () =>
                    addToCart(type: CartItemType.issue, id: detail.id),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.paddingSmall),
        Row(
          children: [
            Expanded(
              child: CustomButton(
                text: AppStrings.gift.tr(),
                backgroundColor: AppColors.surfaceVariant,
                textColor: AppColors.primary,
                isLoading: isAddingGift,
                onPressed: () =>
                    addGiftToCart(type: CartItemType.issue, id: detail.id),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Date line: "May 7, 2026 | Dhu al-Hijjah 1447 AH" ────
  /// Title, issue number, date, article count, price and the intro.
  void _shareIssue(BuildContext buttonContext, IssueDetailModel d) {
    final intro = d.shortIntroduction?.summary.trim() ?? '';
    final summary = intro.length > 300
        ? '${intro.substring(0, 300).trimRight()}…'
        : intro;
    final price = d.isFree
        ? AppStrings.free.tr()
        : '${d.price.toStringAsFixed(2)} ${AppStrings.currencySar.tr()}';

    final lines = [
      '📚 ${d.title}',
      if (d.issueNumber > 0)
        AppStrings.issueLabel.tr(namedArgs: {'number': '${d.issueNumber}'}),
      _headerDate(context, d),
      if (d.articlesCount > 0)
        AppStrings.articlesCountLabel.tr(
          namedArgs: {'count': '${d.articlesCount}'},
        ),
      '${AppStrings.price.tr()}: $price',
      if (summary.isNotEmpty) ...['', summary],
    ];
    ShareHelper.share(
      lines.join('\n'),
      subject: d.title,
      context: buttonContext,
    );
  }

  String _headerDate(BuildContext context, IssueDetailModel d) {
    final greg = d.publishedAt != null
        ? DateFormat('MMM d, yyyy', 'en').format(d.publishedAt!)
        : '';
    final isAr = context.locale.languageCode == 'ar';
    final hMonth = isAr ? d.hMonthNameAr : _hijriMonthEn(d);
    final hijri = '$hMonth ${d.hYear} ${AppStrings.hijriSuffix.tr()}';
    return greg.isEmpty ? hijri : '$greg | $hijri';
  }

  static const _hijriMonthsEn = [
    'Muharram', 'Safar', "Rabi' al-Awwal", "Rabi' al-Thani",
    'Jumada al-Ula', 'Jumada al-Akhirah', 'Rajab', "Sha'ban",
    'Ramadan', 'Shawwal', "Dhu al-Qi'dah", 'Dhu al-Hijjah',
  ];

  /// The API's English month name is a placeholder ("Hijri Month 2"), so
  /// prefer the real name from the month number.
  String _hijriMonthEn(IssueDetailModel d) {
    final n = d.hMonthNumber;
    if (n >= 1 && n <= 12) return _hijriMonthsEn[n - 1];
    return d.hMonthNameEn;
  }
}

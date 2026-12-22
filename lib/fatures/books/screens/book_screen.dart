
// ============================================
// FILE: lib/fatures/books/screens/book_screen.dart
// ============================================

import 'package:albayan/fatures/articles/screens/widgets/rate_experience_sheet.dart';
import 'package:albayan/widgets/custom_icon.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../utils/api_client.dart';
import '../../../utils/constants.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/custom_button.dart';
import '../../../widgets/custom_app_bar.dart';
import '../../../widgets/empty_state_widget.dart';
import '../../cart/data/models/cart_item_model.dart';
import '../../cart/utils/add_to_cart_mixin.dart';
import '../../library/utils/add_to_library_mixin.dart';
import '../../reader/data/models/reader_models.dart';
import '../../reader/data/reader_local_storage.dart';
import '../../reader/screens/reader_screen.dart';
import '../data/datasource/books_remote_data_source.dart';
import '../data/models/book_detail_model.dart';
import 'cubit/book_cubit.dart';
import 'widgets/about_book_tab.dart';
import 'widgets/book_info_bar.dart';
import 'widgets/related_tab.dart';
import 'package:albayan/widgets/logo_placeholder.dart';
import 'widgets/reviews_tab.dart';

class BookScreen extends StatelessWidget {
  final String bookId;
  const BookScreen({super.key, required this.bookId});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => BookCubit(
        BooksRemoteDataSourceImpl(ApiService()),
        bookId: bookId,
      )..load(),
      child: _BookView(bookId:bookId),
    );
  }
}

class _BookView extends StatefulWidget {
  const _BookView({required this.bookId});
  final String bookId;

  @override
  State<_BookView> createState() => _BookViewState();
}

class _BookViewState extends State<_BookView>
    with
        SingleTickerProviderStateMixin,
        AddToCartStateMixin,
        AddToLibraryStateMixin {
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
    final cubit = context.read<BookCubit>();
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
      body: BlocBuilder<BookCubit, BookState>(
        builder: (context, state) {
          if (state.status == BookStatus.loading && state.book == null) {
            return _StatusScaffold(
              title: AppStrings.bookDetails.tr(),
              child: const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            );
          }
          if (state.status == BookStatus.failure && state.book == null) {
            return _StatusScaffold(
              title: AppStrings.bookDetails.tr(),
              child: EmptyStateWidget(
                icon: Icons.wifi_off_rounded,
                message: AppStrings.somethingWentWrong.tr(),
                message2: state.error,
                actionText: AppStrings.retry.tr(),
                onAction: () => context.read<BookCubit>().load(),
              ),
            );
          }

          final book = state.book!;
          return NestedScrollView(
            headerSliverBuilder: (context, _) => [
              _buildHeader(context, state, widget.bookId),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: AppDimensions.paddingMedium,
                    bottom: AppDimensions.paddingSmall,
                  ),
                  child: BookInfoBar(book: book),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabBarDelegate(
                  TabBar(
                    dividerColor: AppColors.cardColor,
                    controller: _tabController,
                    isScrollable: true,
                    labelColor: AppColors.textPrimary,
                    unselectedLabelColor: AppColors.textLight,
                    indicatorColor: AppColors.primary,
                    indicatorWeight: 3,
                    labelStyle: const TextStyle(
                      fontSize: AppDimensions.fontSizeLarge,
                      fontWeight: FontWeight.bold,
                    ),
                    tabs: [
                      Tab(text: AppStrings.aboutBook.tr()),
                      Tab(text: AppStrings.reviews.tr()),
                      Tab(text: AppStrings.relatedBooks.tr()),
                    ],
                  ),
                ),
              ),
            ],
            body: TabBarView(
              controller: _tabController,
              children: [
                AboutBookTab(
                  book: book,
                  onBuyNow: book.isFree || book.isOwned
                      ? null
                      : () => addToCart(
                          type: CartItemType.book,
                          id: widget.bookId,
                        ),
                ),
                ReviewsTab(
                  book: book,
                  comments: state.comments,
                  loadingMore: state.commentsStatus == ListStatus.loadingMore,
                  onLoadMore: () =>
                      context.read<BookCubit>().loadMoreComments(),
                ),
                RelatedTab(
                  items: state.related,
                  loadingMore: state.relatedStatus == ListStatus.loadingMore,
                  onLoadMore: () =>
                      context.read<BookCubit>().loadMoreRelated(),
                  onItemTap: (b) => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BookScreen(bookId: b.id),
                    ),
                  ),
                  onCartTap: (b) =>
                      addToCart(type: CartItemType.book, id: b.id),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: _buildBottomBar(context, widget.bookId),
    );
  }

  // ---- Header (image + title) ----
  Widget _buildHeader(BuildContext context, BookState state, String bookId) {
    final book = state.book!;
    return SliverAppBar(
      pinned: true,
      expandedHeight: 320,
      backgroundColor: const Color(0xFF2A2A2A),
      foregroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.adaptive.arrow_back, color: Colors.white),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Text(
        AppStrings.bookDetails.tr(),
        style: const TextStyle(color: Colors.white, fontSize: 18),
      ),
      centerTitle: false,
      actions: [
        _circleAction(
          isActive: isInLibrary(
            type: LibraryItemType.book,
            id: bookId,
            owned: book.isOwned,
          ),
          isLoading: isAddingToLibrary,
          child: ImageAsset(AppImages.openBook, width: 20, height: 20),
          // Adds to / removes from My Library (`POST /reader/my-library/toggle`).
          onTap: () => toggleLibrary(
            type: LibraryItemType.book,
            id: bookId,
            inLibrary: book.isOwned,
          ),
        ),
        _circleAction(
          child: book.isFavorite
              ? const Icon(Icons.favorite, size: 20, color: AppColors.primary)
              : ImageAsset(AppImages.favorate, width: 20, height: 20),
          onTap: () => context.read<BookCubit>().toggleFavorite(),
        ),
        const SizedBox(width: AppDimensions.paddingMedium),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (book.image != null)
              Image.network(
                book.image!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(color: const Color(0xFF2A2A2A)),
              )
            else
              Container(color: const Color(0xFF2A2A2A)),
            // Darken for legibility
            Container(color: Colors.black.withOpacity(0.45)),
            // Centered cover + title
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(top: kToolbarHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusLarge),
                      child: SizedBox(
                        width: 150,
                        height: 150,
                        child: (book.image != null)
                            ? Image.network(
                                book.image!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                  const LogoPlaceholder(),
                              )
                            : const LogoPlaceholder(),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.paddingMedium),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        book.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: AppDimensions.fontSizeXLarge,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The file is a free preview and the reader doesn't own the book.
  bool _isSample(BookDetailModel book) =>
      book.version.fileType == 'free' && !book.isOwned;

  /// Free book → "Read Now": add it to My Library (no checkout), then read.
  Future<void> _readFree(BookDetailModel book, String bookId) async {
    final added = await addFreeToLibrary(
      type: LibraryItemType.book,
      id: bookId,
      alreadyInLibrary: book.isOwned,
    );
    if (!mounted) return;
    if (added) context.read<BookCubit>().markInLibrary();
    _openReader(book);
  }

  /// Opens the book's PDF (`version.file_url`) in the reader.
  void _openReader(BookDetailModel book) {
    final readerBook = ReaderBook.fromFile(
      id: book.version.id.isNotEmpty ? book.version.id : book.id,
      title: book.version.name,
      fileUrl: book.version.fileUrl,
      fileType: book.version.fileType,
    );
    readerLog('book screen → read: version=${book.version.id} '
        'file_type=${book.version.fileType} owned=${book.isOwned} '
        'file_url=${book.version.fileUrl}');
    if (readerBook == null) {
      readerLog('✖ no file_url on this book version — nothing to open');
      Helpers.showError(AppStrings.readerNoFile.tr());
      return;
    }
    ReaderScreen.open(readerBook);
  }

  /// [isActive] fills the circle maroon with a white book icon — the read
  /// action once the book is in My Library.
  Widget _circleAction({
    required Widget child,
    VoidCallback? onTap,
    bool isActive = false,
    bool isLoading = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppDimensions.paddingSmall),
      child: InkWell(
        onTap: isLoading ? null : onTap,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : Colors.white,
            shape: BoxShape.circle,
          ),
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                )
              : isActive
              ? const Icon(
                  Icons.menu_book_rounded,
                  size: 20,
                  color: AppColors.white,
                )
              : child,
        ),
      ),
    );
  }

  // ---- Bottom bar (switches by tab) ----
  Widget? _buildBottomBar(BuildContext context, String bookId) {
    final state = context.watch<BookCubit>().state;
    final book = state.book;
    if (book == null) return null;

    final isReviews = _tabController.index == 1;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.paddingMedium),
        child: isReviews
            ? (book.allowedRating
                ? CustomButton(
                    text: AppStrings.addRating.tr(),
                    isLoading: state.submittingRating,
                    onPressed: _openRating,
                  )
                : const SizedBox.shrink())
            : book.isFree
            ? SizedBox(
                width: double.infinity,
                child: CustomButton(
                  text: AppStrings.readNow.tr(),
                  isLoading: isAddingToLibrary,
                  onPressed: () => _readFree(book, widget.bookId),
                ),
              )
            : book.isOwned
            ? SizedBox(
                width: double.infinity,
                child: CustomButton(
                  text: AppStrings.readNow.tr(),
                  onPressed: () => _openReader(book),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: CustomButton(
                          text: _isSample(book)
                              ? AppStrings.readSample.tr()
                              : AppStrings.read.tr(),
                          isOutlined: true,
                          textColor: AppColors.primary,
                          onPressed: () => _openReader(book),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.paddingMedium),
                      Expanded(
                        flex: 2,
                        child: CustomButton(
                          text: book.isFree
                              ? AppStrings.addToCart.tr()
                              : '${AppStrings.addToCart.tr()} ${book.effectivePrice.toStringAsFixed(2)} ${AppStrings.currencySar.tr()}',
                          isLoading: isAddingToCart,
                          onPressed: () => addToCart(
                            type: CartItemType.book,
                            id: bookId,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.paddingSmall),
                  SizedBox(
                    width: double.infinity,
                    child: CustomButton(
                      text: AppStrings.gift.tr(),
                      isOutlined: true,
                      textColor: AppColors.primary,
                      isLoading: isAddingGift,
                      onPressed: () => addGiftToCart(
                        type: CartItemType.book,
                        id: book.id,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Pinned TabBar header for the NestedScrollView.
class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  _TabBarDelegate(this.tabBar);

  @override
  double get minExtent => 48;
  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return Container(
      color: AppColors.cardColor,
      alignment: Alignment.centerLeft,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar;
}

/// Shown while the details are loading or failed to load: the content header
/// (with its back button) isn't built yet, so give the user a way back.
class _StatusScaffold extends StatelessWidget {
  const _StatusScaffold({required this.child, this.title = ''});
  final Widget child;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardColor,
      appBar: CustomAppBar(
        title: title,
        color: AppColors.textPrimary,
      ),
      body: SafeArea(top: false, child: child),
    );
  }
}

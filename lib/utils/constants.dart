// ============================================
// FILE: lib/utils/constants.dart  (updated)
// ============================================

import 'package:flutter/material.dart';

// Social Auth Configuration
class SocialAuthConfig {
  /// The "Web client (auto created by Google Service)" OAuth client ID from
  /// Firebase Console → Project settings → Your apps → (scroll to) the
  /// auto-generated Web client, OR Google Cloud Console → APIs & Services →
  /// Credentials → OAuth 2.0 Client IDs → type "Web application".
  /// Required on Android so Google Sign-In can mint a Firebase-verifiable
  /// ID token. Only appears after an Android app's SHA-1 fingerprint has
  /// been registered in Firebase (see setup steps provided separately).
  static const String googleServerClientId =
      '842051961964-ss054l47e13g9tu2tql9rs52l45li3jn.apps.googleusercontent.com';
}

// Feature switches
class FeatureFlags {
  /// "Manage Subscription" on My Subscriptions (Apple's manage-subscription
  /// sheet). Only shown on iOS for subscriptions bought through the App
  /// Store — set to false to hide it.
  static const bool manageSubscriptionEnabled = true;

  /// Email / Mobile tabs on the login and register screens. false = email
  /// login and sign-up only (mobile tabs hidden). Set to true to bring
  /// mobile (OTP) login and sign-up back.
  static const bool mobileLoginEnabled = false;

  /// Features whose backend doesn't exist yet. They stay hidden (rather than
  /// showing "coming soon" or silently discarding input) until it does.
  /// Settings → Redeem Gift (needs a redeem endpoint).
  static const bool redeemGiftEnabled = false;

  /// Profile → reading-hours reminder (needs a profile field).
  static const bool readingHoursEnabled = false;

  /// About Us → "Watch our story" video (needs the video URL).
  static const bool storyVideoEnabled = false;

  /// Settings → Rate Application opens the app's store page. Turn on once
  /// the app is publicly listed (until then Play shows "Item not found").
  static const bool rateAppEnabled = false;

  /// The app's App Store id (digits after `id` in its App Store URL), for
  /// "Rate Application" on iOS. Null hides that entry on iOS.
  static const String? appStoreId = null;
}

/// Apple's standard licensed-application EULA — linked from the
/// subscription sheet (App Review guideline 3.1.2). Replace with your own
/// EULA URL if you upload a custom one in App Store Connect.
const String appleStandardEulaUrl =
    'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

/// In-app purchases for cart orders (books, articles, issues, packages) on
/// the App Store and Google Play. Each order is paid with one *consumable*
/// store product the backend picks for the order (`apple_product_id` /
/// `google_product_id`): either a per-item product (e.g. a book version's
/// `iap.apple_product_id`) or a "price tier" for the order total.
///
/// Store transactions arrive on one shared stream, so they're routed by
/// product id: subscription products all start with
/// [subscriptionProductPrefix]; every other product is an order payment.
class StoreOrderConfig {
  static const String subscriptionProductPrefix = 'albayan.magazine.';

  static bool isOrderProduct(String productId) =>
      productId.isNotEmpty && !productId.startsWith(subscriptionProductPrefix);
}

/// Google Play subscriptions. Must match `applicationId` in
/// android/app/build.gradle.kts and the app in Play Console.
class GooglePlayConfig {
  static const String packageName = 'com.albayan.digitalmagazine';
}

// API Constants
class ApiConstants {
  static String get baseUrl => 'https://staging.albayan.co.uk/api/v1';
  static final navigatorKey = GlobalKey<NavigatorState>();

  // Public
  static const String getCountries = '/public/countries';
  static const String getLanguages = '/public/languages';
  static const String getTranslations = '/public/translations';

  // Auth
  static const String login = '/reader/auth/login';
  static const String register = '/reader/auth/register';
  static const String verifyOtp = '/reader/auth/verify-otp';
  static const String resendOtp = '/reader/auth/resend-otp';
  static const String logout = '/reader/auth/logout';
  static const String profile = '/reader/profile';
  static const String updateProfileLanguage = '/reader/profile/language';
  static const String changePassword = '/reader/profile/change-password';
  static const String verifyProfileEmail = '/reader/profile/verify-email';
  static const String resendProfileEmailOtp =
      '/reader/profile/resend-email-otp';

  // Forgot / Reset Password
  static const String forgotPassword = '/reader/auth/forgot-password';
  static const String verifyForgotPasswordOtp =
      '/reader/auth/verify-forgot-password-otp';
  static const String resetPassword = '/reader/auth/reset-password';

  // Social Auth
  static const String googleAuth = '/reader/auth/google';
  static const String appleAuth = '/reader/auth/apple';

  // Issues Endpoints
  static const String issues = '/public/issues';
  static const String issuesArchiveYears = '/public/issues/archive-years';

  // Corners Endpoints
  static const String corners = '/public/corners';

  static const String articles = '/public/articles';

  static const String authors = '/public/authors';

  // Books Endpoints
  static const String books = '/public/books';

  // Publishers Endpoints
  static const String publishers = '/public/publishers';

  // Search Endpoints
  static const String searchInitial = '/public/search/initial';
  static const String search = '/public/search';

  // Filter option Endpoints
  static const String categories = '/public/categories';
  static const String keywords = '/public/keywords';

  // Reader's Library Endpoints
  static const String myLibrary = '/reader/my-library';
  static const String myLibraryToggle = '/reader/my-library/toggle';
  static const String myLibraryBooks = '/reader/my-library/books';
  static const String myLibraryBooksSync = '/reader/my-library/books/sync';
  static const String myLibraryDocuments = '/reader/my-library/documents';
  static const String myLibraryDocumentsSync =
      '/reader/my-library/documents/sync';
  static String myLibraryDocumentDownload(String id) =>
      '/reader/my-library/documents/$id/download';
  static const String myLibraryMagazineIssues =
      '/reader/my-library/magazine/issues';
  static const String myLibraryMagazineArticles =
      '/reader/my-library/magazine/articles';
  static const String personalCategories = '/reader/personal-categories';
  static String personalCategory(String id) =>
      '/reader/personal-categories/$id';
  static String personalCategoryItems(String id) =>
      '/reader/personal-categories/$id/items';
  static String personalCategoryToggleItem(String id) =>
      '/reader/personal-categories/$id/toggle-item';

  // Offers Endpoints
  static const String offers = '/public/offers';
  static const String packages = '/public/packages';

  // Company / Contact Endpoints
  static const String companyInfo = '/public/company-info';
  static const String contactUs = '/public/contact-us';

  // Favorites Endpoints
  static const String favorites = '/reader/favorites';
  static const String favoritesToggle = '/reader/favorites/toggle';

  // Cart Endpoints
  static const String cart = '/reader/cart';
  static const String cartItems = '/reader/cart/items';
  static const String cartApplyCoupon = '/reader/cart/apply-coupon';
  static const String cartRemoveCoupon = '/reader/cart/remove-coupon';
  static const String cartCheckout = '/reader/cart/checkout';

  // "Buy now" (one item, no cart) — docs/backend-direct-purchase.md.
  // Live on the backend; false falls back to the cart endpoints above
  // (emptied, one item added, checked out).
  static const bool useDirectPurchaseApi = true;
  static const String purchasePreview = '/reader/purchase/preview';
  static const String purchaseCheckout = '/reader/purchase/checkout';
  static const String orders = '/reader/orders';
  static String orderInvoice(String orderId) =>
      '/reader/orders/$orderId/invoice';
  static String orderInvoicePdf(String orderId) =>
      '/reader/orders/$orderId/invoice/pdf';

  // Subscriptions Endpoints
  static const String subscriptionPlans = '/public/subscriptions/plans';
  static const String currentSubscription = '/reader/subscriptions/current';
  static const String subscriptionHistory = '/reader/subscriptions/history';
  static const String purchaseSubscription = '/reader/subscriptions/purchase';
  static const String restoreSubscription = '/reader/subscriptions/restore';
  static const String cancelSubscriptionAutoRenew =
      '/reader/subscriptions/cancel-auto-renew';

  // App Store payment for a pending `apple_iap` order
  static const String verifyApplePayment = '/reader/payments/apple/verify';

  // Google Play payment for a pending `google_play_iap` order
  static const String verifyGooglePayment = '/reader/payments/google/verify';

  // Policies (?policy_type=terms|privacy|financial)
  static const String policies = '/public/policies';

  // Home Endpoints
  // The ordered list of home sections; each item carries its own content
  // `endpoint_url` (section ids are regenerated by the backend, so they are
  // never hardcoded).
  static const String homeSections = '/public/home-sections';
}

// App Colors
class AppColors {
  // Primary Colors (Maroon/Wine palette)
  static const Color primary = Color(0xFF82003C);
  static const Color primaryLight = Color(0xFFA61B57);
  static const Color primaryDark = Color(0xFF5C002A);

  // Accent Colors (Terracotta/Peach palette)
  static const Color accent = Color(0xFFF0785A);
  static const Color accentLight = Color(0xFFF59B85);
  static const Color accentPale = Color(0xFFFDE1D9);

  // Text Colors
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textLight = Color(0xFF9CA3AF);

  // Background & Card Colors
  static const Color background = Color(0xFFFFFCF9);
  static const Color cardColor = Color(0xFFFFF5EB);
  static const Color surface = Color(0xFFFDF0E6);
  static const Color surfaceVariant = Color(0xFFF1E4D8);
  static const Color surfaceDark = Color(0xFFFAE9DC);

  // Functional
  static const Color white = Color(0xFFFFFFFF);
  static const Color error = Color(0xFFDC3545);
  static const Color success = Color(0xFF28A745);
  static const Color warning = Color(0xFFFFC107);
}

// App Images
class AppImages {
  static const String logo = 'assets/images/logo.png';
  static const String splash = 'assets/images/splash.png';
  static const String appleIcon = 'assets/icons/apple.png';
  static const String googleIcon = 'assets/icons/google.png';
  static const String guestIcon = 'assets/icons/guest.png';
  static const String successIllustration = 'assets/images/success.png';
  static const String defaultBanner = 'assets/images/default_banner.png';

  static const String onboarding1 = 'assets/images/onboarding1.png';
  static const String onboarding2 = 'assets/images/onboarding2.png';
  static const String onboarding3 = 'assets/images/onboarding3.png';
  static const String onboardingLogo = 'assets/images/onboardingLogo2.png';

  static const String search = 'assets/icons/search.png';
  static const String searchStatus = 'assets/icons/search-status.png';
  static const String filter = 'assets/icons/filter.png';
  static const String calendar = 'assets/icons/calendar.png';
  static const String noData = 'assets/images/no_data.png';

  static const String favorate = 'assets/icons/favorate.png';
  static const String openBook = 'assets/icons/open_book.png';
  static const String taj = 'assets/icons/taj.png';

  static const String home = 'assets/icons/home.png';
  static const String library = 'assets/icons/library.png';
  static const String search2 = 'assets/icons/search2.png';
  static const String cart = 'assets/icons/cart.png';
  static const String setting = 'assets/icons/setting.png';

  static const String offers = 'assets/icons/offers.png';
  static const String notification = 'assets/icons/notification.png';
}

// App Dimensions
class AppDimensions {
  static const double paddingxSmall = 3.0;
  static const double paddingSmall = 8.0;
  static const double paddingMedium = 16.0;
  static const double paddingLarge = 24.0;
  static const double paddingXLarge = 32.0;

  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 16.0;
  static const double radiusXLarge = 24.0;

  static const double iconSizeSmall = 20.0;
  static const double iconSizeMedium = 24.0;
  static const double iconSizeLarge = 32.0;

  static const double fontSizeSmall = 12.0;
  static const double fontSizeMedium = 14.0;
  static const double fontSizeLarge = 16.0;
  static const double fontSizeXLarge = 20.0;
  static const double fontSizeXXLarge = 24.0;
}

// Storage Keys
class StorageKeys {
  static const String token = 'token';
  static const String refreshToken = 'refresh_token';
  static const String userId = 'user_id';
  static const String userEmail = 'user_email';
  static const String userName = 'user_name';
  static const String isLoggedIn = 'is_logged_in';
  static const String fcmToken = 'fcm_token';
  static const String isAdmin = 'is_admin';
}

/// Sent as the `Accept-Language` header on every API request (see
/// `ApiService`). Kept in sync with the app language: set from the current
/// locale in `MyApp.build` and by `SharedPrefHelper.saveLng` when the user
/// switches language (onboarding or settings).
String lang = 'en';

class AppStrings {
  // ── Onboarding ────────────────────────────────────────────
  static const String onboarding1Title = 'onboarding_1_title';
  static const String onboarding1Subtitle = 'onboarding_1_subtitle';
  static const String onboarding2Title = 'onboarding_2_title';
  static const String onboarding2Subtitle = 'onboarding_2_subtitle';
  static const String onboarding3Title = 'onboarding_3_title';
  static const String onboarding3Subtitle = 'onboarding_3_subtitle';
  static const String onboardingSkip = 'onboarding_skip';
  static const String onboardingGetStarted = 'onboarding_get_started';

  // ── Shared tabs ───────────────────────────────────────────
  static const String tabEmail = 'tab_email';
  static const String tabMobile = 'tab_mobile';

  // ── Login ─────────────────────────────────────────────────
  static const String loginTitle = 'login_title';
  static const String loginSubtitle = 'login_subtitle';
  static const String rememberMe = 'remember_me';
  static const String forgotPassword = 'forgot_password';
  static const String btnLogin = 'btn_login';
  static const String noAccount = 'no_account';
  static const String signUp = 'sign_up';

  // ── Register ──────────────────────────────────────────────
  static const String registerTitle = 'register_title';
  static const String registerSubtitle = 'register_subtitle';
  static const String btnSignUp = 'btn_sign_up';
  static const String orSignUpWith = 'or_sign_up_with';
  static const String agreeToTerms = 'agree_to_terms';

  // ── Forgot Password ───────────────────────────────────────
  static const String forgotPasswordTitle = 'forgot_password_title';
  static const String forgotPasswordSubtitle = 'forgot_password_subtitle';
  static const String btnContinue = 'btn_continue';

  // ── Reset Password ────────────────────────────────────────
  static const String resetPasswordTitle = 'reset_password_title';
  static const String resetPasswordSubtitle = 'reset_password_subtitle';
  static const String btnSave = 'btn_save';

  // ── Shared fields ─────────────────────────────────────────
  static const String labelFirstName = 'label_first_name';
  static const String hintFirstName = 'hint_first_name';
  static const String labelLastName = 'label_last_name';
  static const String hintLastName = 'hint_last_name';
  static const String labelEmail = 'label_email';
  static const String hintEmail = 'hint_email';
  static const String labelPassword = 'label_password';
  static const String hintPassword = 'hint_password';
  static const String labelConfirmPassword = 'label_confirm_password';
  static const String hintConfirmPassword = 'hint_confirm_password';
  static const String labelCountry = 'label_country';
  static const String hintCountry = 'hint_country';
  static const String labelMobilePhone = 'label_mobile_phone';
  static const String hintMobilePhone = 'hint_mobile_phone';

  // ── Social / Guest ────────────────────────────────────────
  static const String orContinueWith = 'or_continue_with';
  static const String continueWithApple = 'continue_with_apple';
  static const String continueWithGoogle = 'continue_with_google';
  static const String continueAsGuest = 'continue_as_guest';

  // ── OTP ───────────────────────────────────────────────────
  static const String otpTitle = 'otp_title';
  static const String otpSubtitle = 'otp_subtitle';
  static const String otpCodeSent = 'otp_code_sent';
  static const String otpResend = 'otp_resend';
  static const String otpResendNow = 'otp_resend_now';
  static const String btnSubmit = 'btn_submit';

  // ── Terms ─────────────────────────────────────────────────
  static const String termsTitle = 'terms_title';
  static const String termsClause1Title = 'terms_clause_1_title';
  static const String termsClause1Body = 'terms_clause_1_body';
  static const String termsClause2Title = 'terms_clause_2_title';
  static const String termsClause2Body = 'terms_clause_2_body';
  static const String termsClause3Title = 'terms_clause_3_title';
  static const String termsClause3Body = 'terms_clause_3_body';
  static const String termsClause4Title = 'terms_clause_4_title';
  static const String termsClause4Body = 'terms_clause_4_body';
  static const String btnDone = 'btn_done';

  // ── Success ───────────────────────────────────────────────
  static const String successTitle = 'success_title';
  static const String successSubtitle = 'success_subtitle';

  // ── Validation ────────────────────────────────────────────
  static const String validationEmailRequired = 'validation_email_required';
  static const String validationEmailInvalid = 'validation_email_invalid';
  static const String validationPasswordRequired =
      'validation_password_required';
  static const String validationPasswordMin = 'validation_password_min';
  static const String validationPasswordLetter = 'validation_password_letter';
  static const String validationConfirmPasswordRequired =
      'validation_confirm_password_required';
  static const String validationPasswordMismatch =
      'validation_password_mismatch';
  static const String validationPhoneRequired = 'validation_phone_required';
  static const String validationPhoneInvalid = 'validation_phone_invalid';
  static const String validationFirstNameRequired =
      'validation_first_name_required';
  static const String validationLastNameRequired =
      'validation_last_name_required';
  static const String validationCountryRequired = 'validation_country_required';
  static const String validationAgreeTerms = 'validation_agree_terms';
  static const String validationOtpRequired = 'validation_otp_required';
  static const String retry = 'retry';
  static const String noResults = 'noResults';
  static const String selectCountry = 'selectCountry';
  static const String searchCountry = 'searchCountry';
  static const String otpResentSuccess = 'otpResentSuccess';
  static const String createNewAccount = 'createNewAccount';
  static const String selectLanguageTitle = 'selectLanguageTitle';
  static const String selectLanguageSubtitle = 'selectLanguageSubtitle';
  static const String searchLanguage = 'searchLanguage';
  static const String issuesTitle = 'issues_title'; // "Issues , {year}"
  static const String searchHint = 'search_hint';
  static const String filterBy = 'filter_by';
  static const String date = 'date';
  static const String from = 'from';
  static const String to = 'to';
  static const String reset = 'reset';
  static const String applyFilter = 'apply_filter';
  static const String noIssuesAvailable =
      'no_issues_available'; // "No Issues Available for {year}"
  static const String checkBackLater = 'check_back_later';
  static const String somethingWentWrong = 'something_went_wrong';
  static const String pleaseTryAgain = 'please_try_again';
  static const String free = 'free';
  static const String currencySar = 'currency_sar';
  static const String detailsPage = 'details_page';
  static const String shortWord = 'short_word';
  static const String issueIndex = 'issue_index';
  static const String editorialStaff = 'editorial_staff';
  static const String read = 'read';
  static const String share = 'share';
  static const String shareBook = 'share_book';
  static const String isbn = 'isbn';
  static const String addToCart = 'add_to_cart';
  static const String addedToCart = 'added_to_cart';
  static const String giftAddedToCart = 'gift_added_to_cart';
  static const String cartSendAsGift = 'cart_send_as_gift';
  static const String cartSendAsGiftDesc = 'cart_send_as_gift_desc';
  static const String cartSendingAsGift = 'cart_sending_as_gift';
  static const String cartGiftOffDesc = 'cart_gift_off_desc';
  static const String cartGiftMixedDesc = 'cart_gift_mixed_desc';
  static const String cartGiftUpdating = 'cart_gift_updating';
  static const String invoiceDownloadFailed = 'invoice_download_failed';
  static const String invoiceDownloaded = 'invoice_downloaded';
  static const String invoiceSaved = 'invoice_saved';
  static const String noAppToOpenPdf = 'no_app_to_open_pdf';
  static const String addedToLibrary = 'added_to_library';
  static const String removedFromLibrary = 'removed_from_library';
  static const String gift = 'gift';
  static const String hijriSuffix = 'hijri_suffix';
  static const String articlesCountLabel = 'articles_count';
  static const String noArticles = 'no_articles';
  static const String search = 'search';
  static const String filter = 'filter';
  static const String fromDate = 'from_date';
  static const String toDate = 'to_date';
  static const String apply = 'apply';
  static const String issueLabel = 'issue_label'; // "Issue {number}"
  static const String article = 'article';
  static const String aboutArticle = 'about_article';
  static const String reviews = 'reviews';
  static const String similarArticle = 'similar_article';
  static const String author = 'author';
  static const String visit = 'visit';
  static const String overviewOfArticle = 'overview_of_article';
  static const String category = 'category';
  static const String addRating = 'add_rating';
  static const String basedOnRatings =
      'based_on_ratings'; // "based on {count} ratings"
  static const String noReviews = 'no_reviews';
  static const String rateYourExperience = 'rate_your_experience';
  static const String rateExperienceDesc = 'rate_experience_desc';
  static const String tellUs = 'tell_us';
  static const String cancel = 'cancel';
  static const String sendFeedback = 'send_feedback';
  static const String feedbackSent = 'feedback_sent';
  static const String rating = 'rating';
  static const String language = 'language';
  static const String price = 'price';
  static const String authorDetails = 'author_details';
  static const String overview = 'overview';
  static const String articlesTab = 'articles_tab';
  static const String booksTab = 'books_tab';
  static const String collectionsCount =
      'collections_count'; // "{count} Collections"
  static const String exploreLatestBooks = 'explore_latest_books';
  static const String readNow = 'read_now';
  static const String noBooks = 'no_books';
  static const String cornersTitle = 'corners_title';
  static const String noCorners = 'no_corners';
  static const String articlesTitle = 'articles_title';
  static const String authorsTitle = 'authors_title';
  static const String noAuthors = 'no_authors';
  static const String authorTypeWriter = 'author_type_writer';
  static const String authorTypeAuthor = 'author_type_author';
  static const String booksCountLabel = 'books_count_label';
  static const String booksTitle = 'books_title';
  static const String bookDetails = 'book_details';
  static const String aboutBook = 'about_book';
  static const String relatedBooks = 'related_books';
  static const String overviewOfBook = 'overview_of_book';
  static const String publisher = 'publisher';
  static const String keywords = 'keywords';
  static const String bookImages = 'book_images';
  static const String discoverAuthorTitle = 'discover_author_title';
  static const String buyNow = 'buy_now';
  static const String doYouFindHelpful = 'do_you_find_helpful';
  static const String noRelatedBooks = 'no_related_books';
  static const String publisherHouse = 'publisher_house';
  static const String aboutPublisherHouse = 'about_publisher_house';
  static const String discoverBooksTitle = 'discover_books_title';
  static const String discoverBtn = 'discover_btn';
  static const String noPublisherBooks = 'no_publisher_books';

  // ── Offers ────────────────────────────────────────────────
  static const String offersTitle = 'offers_title';
  static const String tabAll = 'tab_all';
  static const String tabPackage = 'tab_package';
  static const String tabIssuesOffer = 'tab_issues_offer';
  static const String offerEndsInList = 'offer_ends_in_list';
  static const String offerEndsInDetail = 'offer_ends_in_detail';
  static const String daysLabel = 'days_label';
  static const String hoursLabel = 'hours_label';
  static const String minutesLabel = 'minutes_label';
  static const String secondsLabel = 'seconds_label';
  static const String itemsIncludedInPackage = 'items_included_in_package';
  static const String pagesLabel = 'pages_label';
  static const String noOffers = 'no_offers';
  static const String offerBook = 'offer_book';
  static const String offerPackage = 'offer_package';
  static const String offerIssue = 'offer_issue';
  static const String offerArticle = 'offer_article';

  // ── Notifications ─────────────────────────────────────────
  static const String notificationsTitle = 'notifications_title';
  static const String today = 'today';
  static const String yesterday = 'yesterday';
  static const String hoursAgo = 'hours_ago';
  static const String noNotifications = 'no_notifications';

  // ── Search screen (recent search / hashtags / articles) ────
  static const String recentSearch = 'recent_search';
  static const String popularHashtag = 'popular_hashtag';
  static const String freshArticles = 'fresh_articles';

  // ── Advanced Search ──────────────────────────────────────
  static const String advancedSearch = 'advanced_search';
  static const String writers = 'writers';
  static const String chooseWriters = 'choose_writers';
  static const String type = 'type';
  static const String issuesTab = 'issues_tab';
  static const String priceRange = 'price_range';
  static const String chooseCategory = 'choose_category';
  static const String chooseCorner = 'choose_corner';
  static const String viewResult = 'view_result';

  // ── Cart / Checkout ──────────────────────────────────────────
  static const String myCart = 'my_cart';
  static const String applyPromoCodeHint = 'apply_promo_code_hint';
  static const String applied = 'applied';
  static const String invalidPromoCode = 'invalid_promo_code';
  static const String orderSummary = 'order_summary';
  static const String subtotal = 'subtotal';
  static const String totalAmount = 'total_amount';
  static const String taxes = 'taxes';
  static const String discount = 'discount';
  static const String promoCode = 'promo_code';
  static const String checkOut = 'check_out';
  static const String confirmYourOrder = 'confirm_your_order';
  static const String items = 'items';
  static const String back = 'back';
  static const String proceedToPayment = 'proceed_to_payment';
  static const String paymentSuccessful = 'payment_successful';
  static const String paymentSuccessDesc = 'payment_success_desc';
  static const String viewOrder = 'view_order';
  static const String downloadInvoice = 'download_invoice';
  static const String orderNumber = 'order_number';
  static const String invoiceNumber = 'invoice_number';
  static const String paymentReference = 'payment_reference';
  static const String paymentNotCompleted = 'payment_not_completed';
  static const String storeOrderNotAvailable = 'store_order_not_available';
  static const String orderPurchasePending = 'order_purchase_pending';
  static const String orderPaymentRecovered = 'order_payment_recovered';
  static const String orderPaymentVerifying = 'order_payment_verifying';
  static const String payWithAppStore = 'pay_with_app_store';
  static const String payWithGooglePlay = 'pay_with_google_play';
  static const String playOrderNotAvailable = 'play_order_not_available';
  static const String orderPaymentVerifyingAndroid =
      'order_payment_verifying_android';
  static const String playOrderAlreadyOwned = 'play_order_already_owned';
  static const String storeSingleItemOnly = 'store_single_item_only';
  static const String mobileAppPaymentRequired = 'mobile_app_payment_required';
  static const String cartTypeBook = 'cart_type_book';
  static const String cartTypeArticle = 'cart_type_article';
  static const String cartTypeIssue = 'cart_type_issue';
  static const String cartTypePackage = 'cart_type_package';

  // ── Main Tab Bar ──────────────────────────────────────────
  static const String navHome = 'nav_home';
  static const String navLibrary = 'nav_library';
  static const String navSearch = 'nav_search';
  static const String navCart = 'nav_cart';
  static const String navSettings = 'nav_settings';

  // ── Library ───────────────────────────────────────────────
  static const String libraryTitle = 'library_title';
  static const String libraryEmptyTitle = 'library_empty_title';
  static const String libraryEmptySubtitle = 'library_empty_subtitle';
  static const String libraryTabMyLibrary = 'library_tab_my_library';
  static const String libraryTabCategories = 'library_tab_categories';
  static const String libraryTabFavorites = 'library_tab_favorites';
  static const String libraryBooks = 'library_books';
  static const String libraryMyDocuments = 'library_my_documents';
  static const String libraryAlbayanMagazine = 'library_albayan_magazine';
  static const String libraryBooksCount =
      'library_books_count'; // "{count} Book"
  static const String libraryDocumentsCount =
      'library_documents_count'; // "{count} Documents"
  static const String libraryItemsCount =
      'library_items_count'; // "{count} Items"
  static const String libraryNoCategories = 'library_no_categories';
  static const String categoryNoBooks = 'category_no_books';
  static const String categoryNoIssues = 'category_no_issues';
  static const String categoryNoArticles = 'category_no_articles';
  static const String libraryNoCategoryTitle = 'library_no_category_title';
  static const String libraryAddNewCategory = 'library_add_new_category';
  static const String libraryCategoryNameHint = 'library_category_name_hint';
  static const String libraryCategoryCreated = 'library_category_created';
  static const String libraryCategoryDeleted = 'library_category_deleted';
  static const String libraryDeleteCategoryTitle =
      'library_delete_category_title';
  static const String libraryDeleteCategoryMessage =
      'library_delete_category_message';
  static const String libraryDeleteCategoryErrorTitle =
      'library_delete_category_error_title';
  static const String libraryDeleteCategoryNotEmpty =
      'library_delete_category_not_empty';
  static const String libraryYesDelete = 'library_yes_delete';
  static const String librarySave = 'library_save';
  static const String categoryNoBookTitle = 'category_no_book_title';
  static const String categoryNoIssueTitle = 'category_no_issue_title';
  static const String categoryNoArticleTitle = 'category_no_article_title';
  static const String categoryAddNewBook = 'category_add_new_book';
  static const String categoryAddNewIssue = 'category_add_new_issue';
  static const String categoryAddNewArticle = 'category_add_new_article';
  static const String categoryAddBookTo =
      'category_add_book_to'; // "Add Book to {name}"
  static const String categoryAddIssueTo = 'category_add_issue_to';
  static const String categoryAddArticleTo = 'category_add_article_to';
  static const String categoryChooseFromLibrary =
      'category_choose_from_library';
  static const String categoryItemsAdded = 'category_items_added';
  static const String categoryItemRemoved = 'category_item_removed';
  static const String libraryNoFavorites = 'library_no_favorites';
  static const String libraryNoItems = 'library_no_items';
  static const String libraryMagazineIssuesTab = 'library_magazine_issues_tab';
  static const String libraryMagazineArticlesTab =
      'library_magazine_articles_tab';
  static const String libraryIssuesCount =
      'library_issues_count'; // "{count} Issues"
  static const String libraryArticlesCount =
      'library_articles_count'; // "{count} Articles"
  static const String libraryNoDocuments = 'library_no_documents';
  static const String libraryAddDocumentsTitle = 'library_add_documents_title';
  static const String libraryChooseFromPhone = 'library_choose_from_phone';
  static const String libraryDocumentTitleLabel =
      'library_document_title_label';
  static const String libraryDocumentTitleHint = 'library_document_title_hint';
  static const String libraryUpload = 'library_upload';
  static const String libraryDocumentUploaded = 'library_document_uploaded';
  static const String libraryDocumentDeleted = 'library_document_deleted';
  static const String libraryDeleteDocumentTitle =
      'library_delete_document_title';
  static const String libraryDeleteDocumentMessage =
      'library_delete_document_message';
  static const String delete = 'delete';

  // ── Cart ──────────────────────────────────────────────────
  static const String cartTitle = 'cart_title';
  static const String cartEmptyTitle = 'cart_empty_title';
  static const String cartEmptySubtitle = 'cart_empty_subtitle';

  // ── Search ────────────────────────────────────────────────
  static const String searchTitle = 'search_title';
  static const String searchEmptyTitle = 'search_empty_title';
  static const String searchEmptySubtitle = 'search_empty_subtitle';

  // ── Settings ──────────────────────────────────────────────
  static const String settingsTitle = 'settings_title';
  static const String myAccount = 'my_account';
  static const String logout = 'logout';
  static const String logoutConfirmTitle = 'logout_confirm_title';
  static const String logoutConfirmMessage = 'logout_confirm_message';

  // ── Settings ──
  static const String settingsGeneral = 'settings_general';
  static const String settingsAbout = 'settings_about';
  static const String myProfile = 'my_profile';
  static const String mySubscriptions = 'my_subscriptions';
  static const String myOrder = 'my_order';
  static const String settingsArchive = 'settings_archive';
  static const String archiveYearLabel =
      'archive_year_label'; // "{h} H / {g} G"
  static const String noArchiveYears = 'no_archive_years';
  static const String restorePurchases = 'restore_purchases';
  static const String redeemGift = 'redeem_gift';
  static const String changePassword = 'change_password';
  static const String changeLanguage = 'change_language';
  static const String contactUs = 'contact_us';
  static const String aboutUs = 'about_us';
  static const String rateApplication = 'rate_application';
  static const String privacyPolicy = 'privacy_policy';
  static const String termsConditions = 'terms_conditions';
  static const String profileTitle = 'profile_title';
  static const String phoneNumber = 'phone_number';
  static const String chooseCountry = 'choose_country';
  static const String readingHours = 'reading_hours';
  static const String readingHour = 'reading_hour';
  static const String readingMinutes = 'reading_minutes';
  static const String timeAm = 'time_am';
  static const String timePm = 'time_pm';
  static const String saveChange = 'save_change';
  static const String subActive = 'sub_active';
  static const String monthsCount = 'months_count';
  static const String startDate = 'start_date';
  static const String endDate = 'end_date';
  static const String autoRenewal = 'auto_renewal';
  static const String renewsOn = 'renews_on';
  static const String toggleOn = 'toggle_on';
  static const String toggleOff = 'toggle_off';
  static const String planAnnual = 'plan_annual';
  static const String planPremium = 'plan_premium';
  static const String subUpgrade = 'sub_upgrade';
  static const String manageSubscription = 'manage_subscription';
  static const String noSubscriptionTitle = 'no_subscription_title';
  static const String noSubscriptionDesc = 'no_subscription_desc';
  static const String planMonthly = 'plan_monthly';
  static const String planQuarterly = 'plan_quarterly';
  static const String planSemiAnnual = 'plan_semi_annual';
  static const String subExpired = 'sub_expired';
  static const String subCancelled = 'sub_cancelled';
  static const String subPending = 'sub_pending';
  static const String subCurrentPlan = 'sub_current_plan';
  static const String subscriptionHistory = 'subscription_history';
  static const String upgradePlanTitle = 'upgrade_plan_title';
  static const String choosePlanTitle = 'choose_plan_title';
  static const String upgradePlanDesc = 'upgrade_plan_desc';
  static const String subscribeNow = 'subscribe_now';
  static const String subPurchaseSuccess = 'sub_purchase_success';
  static const String storeUnavailable = 'store_unavailable';
  static const String storeProductNotFound = 'store_product_not_found';
  static const String purchasePending = 'purchase_pending';
  static const String purchasesRestored = 'purchases_restored';
  static const String subAutoRenewNotice = 'sub_auto_renew_notice';
  static const String termsOfUse = 'terms_of_use';
  static const String subManagedElsewhereTitle = 'sub_managed_elsewhere_title';
  static const String subManagedElsewhereDesc = 'sub_managed_elsewhere_desc';
  static const String storeNameAppStore = 'store_name_app_store';
  static const String storeNameGooglePlay = 'store_name_google_play';
  static const String storeNameWeb = 'store_name_web';
  static const String gotIt = 'got_it';
  static const String cancelAutoRenew = 'cancel_auto_renew';
  static const String cancelAutoRenewConfirm = 'cancel_auto_renew_confirm';
  static const String autoRenewCancelled = 'auto_renew_cancelled';
  static const String playStoreUnavailable = 'play_store_unavailable';
  static const String playProductNotFound = 'play_product_not_found';
  static const String subAutoRenewNoticeAndroid =
      'sub_auto_renew_notice_android';
  static const String noPlansAvailable = 'no_plans_available';
  static const String viewAllSubscriptions = 'view_all_subscriptions';
  static const String noSubscriptionHistory = 'no_subscription_history';
  static const String noActiveSubscriptions = 'no_active_subscriptions';
  static const String noExpiredSubscriptions = 'no_expired_subscriptions';
  static const String subFeatureIssues = 'sub_feature_issues';
  static const String subFeatureArchive = 'sub_feature_archive';
  static const String subFeatureAutoRenew = 'sub_feature_auto_renew';
  static const String subFeatureTrial = 'sub_feature_trial';
  static const String subFeatureNoTrial = 'sub_feature_no_trial';
  static const String subFeaturePlatforms = 'sub_feature_platforms';
  static const String statusCompleted = 'status_completed';
  static const String statusProcessing = 'status_processing';
  static const String statusCancelled = 'status_cancelled';
  static const String orderHash = 'order_hash';
  static const String itemsCount = 'items_count';
  static const String noOrders = 'no_orders';
  static const String orderDetails = 'order_details';
  static const String viewInvoice = 'view_invoice';
  static const String invoiceTitle = 'invoice_title';
  static const String sellerInformation = 'seller_information';
  static const String customerInformation = 'customer_information';
  static const String companyName = 'company_name';
  static const String customerName = 'customer_name';
  static const String addressLabel = 'address_label';
  static const String mobileNumber = 'mobile_number';
  static const String taxNumber = 'tax_number';
  static const String itemsImageName = 'items_image_name';
  static const String priceLabel = 'price_label';
  static const String totalLabel = 'total_label';
  static const String noPurchasesRestored = 'no_purchases_restored';
  static const String backToHome = 'back_to_home';
  static const String giftCode = 'gift_code';
  static const String giftMessage = 'gift_message';
  static const String getTheApp = 'get_the_app';
  static const String androidLink = 'android_link';
  static const String iosLink = 'ios_link';
  static const String viewOrderDetails = 'view_order_details';
  static const String enterCode = 'enter_code';
  static const String redeem = 'redeem';
  static const String currentPassword = 'current_password';
  static const String newPassword = 'new_password';
  static const String confirmNewPassword = 'confirm_new_password';
  static const String retypePasswordHint = 'retype_password_hint';
  static const String newPasswordHint = 'new_password_hint';
  static const String fieldRequired = 'field_required';
  static const String verificationCode = 'verification_code';
  static const String otpSentTo = 'otp_sent_to';
  static const String codeSentPhone = 'code_sent_phone';
  static const String codeSentEmail = 'code_sent_email';
  static const String profileUpdated = 'profile_updated';
  static const String emailVerified = 'email_verified';
  static const String resendIn = 'resend_in';
  static const String successExclaim = 'success_exclaim';
  static const String passwordChanged = 'password_changed';
  static const String fullName = 'full_name';
  static const String messageLabel = 'message_label';
  static const String writeMessageHint = 'write_message_hint';
  static const String callUs = 'call_us';
  static const String magazineName = 'magazine_name';
  static const String aboutMagazineDesc = 'about_magazine_desc';
  static const String ourMission = 'our_mission';
  static const String ourMissionDesc1 = 'our_mission_desc1';
  static const String ourMissionDesc2 = 'our_mission_desc2';
  static const String featureLibraryTitle = 'feature_library_title';
  static const String featureLibraryDesc = 'feature_library_desc';
  static const String featurePersonalTitle = 'feature_personal_title';
  static const String featurePersonalDesc = 'feature_personal_desc';
  static const String featureAnywhereTitle = 'feature_anywhere_title';
  static const String featureAnywhereDesc = 'feature_anywhere_desc';
  static const String watchOurStory = 'watch_our_story';
  static const String copyrightText = 'copyright_text';
  static const String versionLabel = 'version_label';
  static const String thanksFeedback = 'thanks_feedback';
  static const String thanksFeedbackDesc = 'thanks_feedback_desc';
  static const String logoutTitle = 'logout_title';
  static const String logoutQuestion = 'logout_question';
  static const String yesLogout = 'yes_logout';
  static const String featureComingSoon = 'feature_coming_soon';
  static const String policyNotAvailable = 'policy_not_available';
  static const String guestModeTitle = 'guest_mode_title';
  static const String guestModeSubtitle = 'guest_mode_subtitle';
  static const String login = 'login';
  static const String loginToUseFavorites = 'login_to_use_favorites';
  static const String loginToAddToCart = 'login_to_add_to_cart';
  static const String loginToBuy = 'login_to_buy';
  static const String confirmPurchase = 'confirm_purchase';
  static const String confirmPurchaseDesc = 'confirm_purchase_desc';
  static const String confirmGiftPurchase = 'confirm_gift_purchase';
  static const String confirmGiftPurchaseDesc = 'confirm_gift_purchase_desc';
  static const String loginToUseLibrary = 'login_to_use_library';
  static const String loginToViewLibrary = 'login_to_view_library';

  // ── Home ──────────────────────────────────────────────────
  static const String homeGreeting = 'home_greeting'; // "Hello, {name}"
  static const String homeTagline = 'home_tagline';
  static const String homeGuestName = 'home_guest_name';
  static const String homeReaderName = 'home_reader_name';
  static const String seeAll = 'see_all';
  static const String homeLatestIssues = 'home_latest_issues';
  static const String homeBestBooks = 'home_best_books';
  static const String homeFreshNews = 'home_fresh_news';
  static const String homeRecommendations = 'home_recommendations';
  static const String chooseDate = 'choose_date';
  static const String offerOff = 'offer_off'; // the "OFF" under a discount

  // ── Errors ────────────────────────────────────────────────
  static const String errorConnectionTimeout = 'error_connection_timeout';
  static const String errorServerTimeout = 'error_server_timeout';
  static const String errorNoInternet = 'error_no_internet';
  static const String errorUnexpected = 'error_unexpected';
  static const String sessionExpired = 'session_expired';
  static const String errorInvalidResponse = 'error_invalid_response';
  static const String authErrorAppleUnavailable =
      'auth_error_apple_unavailable';
  static const String authErrorSocialFailed = 'auth_error_social_failed';
  static const String authErrorAccountDisabled = 'auth_error_account_disabled';
  static const String authErrorAccountExists = 'auth_error_account_exists';
  static const String authErrorTooManyRequests = 'auth_error_too_many_requests';

  // ── Book reader ───────────────────────────────────────────
  static const String readerDownloading = 'reader_downloading';
  static const String readerOpenFailed = 'reader_open_failed';
  static const String readerSearchHint = 'reader_search_hint';
  static const String readerNoMatches = 'reader_no_matches';
  static const String readerPageOf = 'reader_page_of';
  static const String readerPage = 'reader_page';
  static const String readerBookmarks = 'reader_bookmarks';
  static const String readerHighlights = 'reader_highlights';
  static const String readerNoBookmarks = 'reader_no_bookmarks';
  static const String readerNoHighlights = 'reader_no_highlights';
  static const String readerBookmarkAdded = 'reader_bookmark_added';
  static const String readerBookmarkRemoved = 'reader_bookmark_removed';
  static const String readerHighlightAdded = 'reader_highlight_added';
  static const String readerCopy = 'reader_copy';
  static const String readerCopied = 'reader_copied';
  static const String readerHighlight = 'reader_highlight';
  static const String readerGoToPage = 'reader_go_to_page';
  static const String readerGo = 'reader_go';
  static const String readerViewOptions = 'reader_view_options';
  static const String readerContinuous = 'reader_continuous';
  static const String readerSinglePage = 'reader_single_page';
  static const String readerVertical = 'reader_vertical';
  static const String readerHorizontal = 'reader_horizontal';
  static const String readSample = 'read_sample';
  static const String readerSampleBadge = 'reader_sample_badge';
  static const String readerNoFile = 'reader_no_file';
  static const String readerReadAloud = 'reader_read_aloud';
  static const String readerStopReading = 'reader_stop_reading';
  static const String readerNothingToRead = 'reader_nothing_to_read';
  static const String readerListening = 'reader_listening';
  static const String readerMicUnavailable = 'reader_mic_unavailable';
  static const String readerBookmarkPage = 'reader_bookmark_page';
  static const String readerRemoveBookmark = 'reader_remove_bookmark';
  static const String readerZoomIn = 'reader_zoom_in';
  static const String readerZoomOut = 'reader_zoom_out';
  static const String readerScrollDirection = 'reader_scroll_direction';
  static const String readerMore = 'reader_more';
  static const String readerVoiceSearch = 'reader_voice_search';

  // ── Contact / About ───────────────────────────────────────
  static const String cannotOpenLink = 'cannot_open_link';
  static const String contactSubjectLabel = 'contact_subject_label';
  static const String contactSubjectInquiry = 'contact_subject_inquiry';
  static const String contactSubjectComplaint = 'contact_subject_complaint';
  static const String contactSubjectFeedback = 'contact_subject_feedback';
  static const String contactSubjectSupport = 'contact_subject_support';
  static const String contactMessageSent = 'contact_message_sent';
  static const String contactDetailsTitle = 'contact_details_title';
  static const String websiteLabel = 'website_label';
  static const String phoneLabel = 'phone_label';
  static const String whatsappLabel = 'whatsapp_label';
  static const String vatNumberLabel = 'vat_number_label';
  static const String companyInfoTitle = 'company_info_title';
}

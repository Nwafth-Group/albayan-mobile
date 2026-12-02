// ============================================
// FILE: lib/fatures/cart/screens/confirm_order_screen.dart
// ============================================

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../utils/api_client.dart';
import '../../../utils/app_navigator.dart';
import '../../../utils/constants.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/custom_button.dart';
import '../../settings/data/datasource/app_store_purchase_service.dart'
    show StorePurchaseException, StorePurchaseFailure;
import '../data/datasource/cart_remote_data_source.dart';
import '../data/datasource/order_payment_store.dart';
import '../data/models/cart_item_model.dart';
import '../data/models/cart_model.dart';
import '../data/models/cart_payment_method.dart';
import '../data/models/checkout_order_model.dart';
import 'payment_success_screen.dart';
import 'widgets/cart_item_card.dart';
import 'widgets/order_summary_card.dart';

class ConfirmOrderScreen extends StatefulWidget {
  final List<CartItemModel> items;
  final CartSummaryModel summary;

  /// Called right after a successful checkout, before navigating to
  /// [PaymentSuccessScreen] — lets the caller (the Cart tab) refresh its own
  /// cubit, since this screen is pushed as a separate route and has no
  /// access to it.
  final VoidCallback? onCheckoutComplete;

  const ConfirmOrderScreen({
    super.key,
    required this.items,
    required this.summary,
    this.onCheckoutComplete,
  });

  @override
  State<ConfirmOrderScreen> createState() => _ConfirmOrderScreenState();
}

class _ConfirmOrderScreenState extends State<ConfirmOrderScreen> {
  final CartRemoteDataSource _cartDataSource = CartRemoteDataSourceImpl(
    ApiService(),
  );

  bool _isCheckingOut = false;

  /// iOS / Android: orders are paid through the platform's store (App
  /// Store / Google Play); null elsewhere.
  final OrderPaymentStore? _store = OrderPaymentStore.current;

  /// The store price tier for this cart, for showing the store's localized
  /// price — what the reader is actually charged — on the button.
  ProductDetails? _storeProduct;

  bool get _isIOS => _store?.paymentMethod == CartPaymentMethod.appleIap;

  @override
  void initState() {
    super.initState();
    final store = _store;
    final productId = store?.productIdOf(widget.summary);
    if (store != null && productId != null) {
      store
          .loadProduct(productId)
          .then((p) {
            if (mounted && p != null) setState(() => _storeProduct = p);
          })
          .catchError((_) {});
    }
  }

  Future<void> _checkout() async {
    if (_isCheckingOut) return;
    setState(() => _isCheckingOut = true);
    if (_store != null) {
      await _checkoutWithStore(_store);
      if (mounted) setState(() => _isCheckingOut = false);
      return;
    }
    try {
      // No payment-method picker exists yet, so this defaults to the
      // simulated method — matching the simulated success below until a
      // real payment method selection UI and gateway are wired up.
      final order = await _cartDataSource.checkout(
        CartPaymentMethod.simulatedPayment,
      );
      // The order exists either way, so let the Cart tab re-sync with the
      // server (it clears optimistically and reconciles in the background).
      widget.onCheckoutComplete?.call();
      if (!mounted) return;

      if (!order.isPaid) {
        // e.g. `payment_status: "Pending"` / "Failed" — don't claim success.
        Helpers.showError(AppStrings.paymentNotCompleted.tr());
        AppNavigator.pop();
        return;
      }

      // Replace rather than push: once payment succeeds, going "back" from
      // the success screen should not be able to land the user back on this
      // confirm-and-pay screen and let them submit the same order twice.
      AppNavigator.pushReplacement(PaymentSuccessScreen(order: order));
    } catch (_) {
      // ApiService already surfaced the error via a snackbar.
    } finally {
      if (mounted) setState(() => _isCheckingOut = false);
    }
  }

  /// iOS / Android (App Review 3.1.1, Play Payments policy): digital
  /// content is paid through the platform's store. Checkout creates a
  /// pending `apple_iap` / `google_play_iap` order, the store charges its
  /// price tier, and the backend marks it paid once it verifies the
  /// purchase.
  Future<void> _checkoutWithStore(OrderPaymentStore store) async {
    // No store product for this cart (item not sold in the store, or more
    // than one item) — don't create an order that can't be paid.
    final summary = widget.summary.forStoreOrder();
    if (store.productIdOf(summary) == null && summary.totalAmount > 0) {
      Helpers.showError(
        (widget.items.length > 1
                ? AppStrings.storeSingleItemOnly
                : _isIOS
                ? AppStrings.storeOrderNotAvailable
                : AppStrings.playOrderNotAvailable)
            .tr(),
      );
      return;
    }
    try {
      var order = await _cartDataSource.checkout(store.paymentMethod);
      // A free order (e.g. a 100% coupon) comes back already paid.
      if (!_isPaid(order)) {
        order = await store.pay(order);
      }
      widget.onCheckoutComplete?.call();
      debugPrint('IAP order checkout done: payment_status='
          '${order.paymentStatus} mounted=$mounted');
      if (!mounted) return;
      if (!_isPaid(order)) {
        Helpers.showError(AppStrings.paymentNotCompleted.tr());
        return;
      }
      AppNavigator.pushReplacement(PaymentSuccessScreen(order: order));
    } on StorePurchaseException catch (e) {
      debugPrint('IAP order checkout failed: ${e.reason.name} ${e.message}');
      if (!mounted) return;
      switch (e.reason) {
        case StorePurchaseFailure.cancelled:
          break;
        case StorePurchaseFailure.unavailable:
          Helpers.showError(
            (_isIOS
                    ? AppStrings.storeUnavailable
                    : AppStrings.playStoreUnavailable)
                .tr(),
          );
        case StorePurchaseFailure.productNotFound:
          Helpers.showError(
            (_isIOS
                    ? AppStrings.storeOrderNotAvailable
                    : AppStrings.playOrderNotAvailable)
                .tr(),
          );
        case StorePurchaseFailure.pending:
          AppNavigator.showSnackBar(AppStrings.orderPurchasePending.tr());
          AppNavigator.pop();
        case StorePurchaseFailure.serverRejected:
          // The store charged the reader; the purchase stays unfinished
          // and is re-sent on the next launch / Restore Purchases.
          AppNavigator.showSnackBar(
            (_isIOS
                    ? AppStrings.orderPaymentVerifying
                    : AppStrings.orderPaymentVerifyingAndroid)
                .tr(),
          );
          AppNavigator.pop();
        case StorePurchaseFailure.failed:
          Helpers.showError(
            (e.message?.trim().isNotEmpty ?? false)
                ? e.message!
                : AppStrings.somethingWentWrong.tr(),
          );
      }
    } catch (e) {
      // ApiService already surfaced the error via a snackbar.
      debugPrint('IAP order checkout error: $e');
    }
  }

  /// Unlike [CheckoutOrderModel.isPaid], a missing status isn't taken as
  /// paid: a store-paid order is pending until the store payment is
  /// verified.
  static bool _isPaid(CheckoutOrderModel order) =>
      order.paymentStatus?.toLowerCase() == 'paid';

  String get _payButtonText {
    if (_store == null) return AppStrings.proceedToPayment.tr();
    final label =
        (_isIOS ? AppStrings.payWithAppStore : AppStrings.payWithGooglePlay)
            .tr();
    final price = _storeProduct?.price;
    return price == null ? label : '$label · $price';
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;

    return PopScope(
      // Block back navigation (gesture/hardware/AppBar) while the checkout
      // request is in flight, so it can't be abandoned mid-request.
      canPop: !_isCheckingOut,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppDimensions.paddingMedium,
                ),
                child: Text(
                  AppStrings.confirmYourOrder.tr(),
                  style: const TextStyle(
                    fontSize: AppDimensions.fontSizeXLarge,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.paddingMedium,
                    0,
                    AppDimensions.paddingMedium,
                    AppDimensions.paddingLarge,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(
                        AppDimensions.paddingMedium,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusLarge,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            AppStrings.items.tr(),
                            style: const TextStyle(
                              fontSize: AppDimensions.fontSizeLarge,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: AppDimensions.paddingMedium),
                          for (final item in items) ...[
                            _ItemRow(
                              item: item,
                              currency: widget.summary.currency,
                            ),
                            if (item != items.last)
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppDimensions.paddingSmall,
                                ),
                                child: Divider(
                                  height: 1,
                                  color: AppColors.surfaceVariant,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.paddingLarge),
                    OrderSummaryCard(
                      summary: _store == null
                          ? widget.summary
                          : widget.summary.forStoreOrder(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppDimensions.paddingMedium),
                child: Row(
                  children: [
                    Expanded(
                      child: CustomButton(
                        text: AppStrings.back.tr(),
                        isOutlined: true,
                        textColor: AppColors.primary,
                        onPressed: _isCheckingOut
                            ? null
                            : () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.paddingMedium),
                    Expanded(
                      flex: 2,
                      child: CustomButton(
                        text: _payButtonText,
                        isLoading: _isCheckingOut,
                        onPressed: _checkout,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final CartItemModel item;
  final String? currency;
  const _ItemRow({required this.item, this.currency});

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: AppColors.surfaceVariant,
      child: Icon(cartTypeIcon(item.type), color: AppColors.textLight),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          child: SizedBox(
            width: 76,
            height: 90,
            child: (item.image != null && item.image!.isNotEmpty)
                ? Image.network(
                    item.image!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => placeholder,
                  )
                : placeholder,
          ),
        ),
        const SizedBox(width: AppDimensions.paddingSmall),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.subLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppDimensions.fontSizeSmall,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (item.isGift) const CartGiftBadge(),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: AppDimensions.fontSizeMedium,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  height: 1.25,
                ),
              ),
              if (item.hasAuthor) ...[
                const SizedBox(height: 3),
                Text(
                  item.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: AppDimensions.fontSizeSmall,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              CartItemPrice(item: item, currency: currency),
            ],
          ),
        ),
      ],
    );
  }
}

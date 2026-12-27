// ============================================
// FILE: lib/fatures/cart/screens/widgets/purchase_confirm_sheet.dart
// ============================================
//
// "Buy now" confirmation: the item, what it costs, and one button that
// pays for it — through the App Store / Google Play on iOS / Android
// (App Review 3.1.1, Play Payments policy), the simulated method elsewhere.
// Opened by [BuyNowStateMixin] with the quote from
// `DirectPurchaseRemoteDataSource.preview`.

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../../utils/api_client.dart';
import '../../../../utils/app_navigator.dart';
import '../../../../utils/constants.dart';
import '../../../../utils/helpers.dart';
import '../../../../widgets/custom_button.dart';
import '../../../settings/data/datasource/app_store_purchase_service.dart'
    show StorePurchaseException, StorePurchaseFailure;
import '../../data/datasource/direct_purchase_remote_data_source.dart';
import '../../data/datasource/order_payment_store.dart';
import '../../data/models/cart_item_model.dart';
import '../../data/models/cart_model.dart';
import '../../data/models/cart_payment_method.dart';
import '../../data/models/checkout_order_model.dart';
import '../../utils/cart_format.dart';
import '../payment_success_screen.dart';
import 'cart_item_card.dart';
import 'order_summary_card.dart';

/// Shows the confirmation for buying [quote]'s item ([type] / [id]).
Future<void> showPurchaseConfirmSheet(
  BuildContext context, {
  required CartModel quote,
  required CartItemType type,
  required String id,
  required bool isGift,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Dragging away mid-payment isn't allowed; the barrier and back
    // button respect the sheet's PopScope instead.
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black38,
    builder: (_) =>
        _PurchaseConfirmSheet(quote: quote, type: type, id: id, isGift: isGift),
  );
}

class _PurchaseConfirmSheet extends StatefulWidget {
  final CartModel quote;
  final CartItemType type;
  final String id;
  final bool isGift;

  const _PurchaseConfirmSheet({
    required this.quote,
    required this.type,
    required this.id,
    required this.isGift,
  });

  @override
  State<_PurchaseConfirmSheet> createState() => _PurchaseConfirmSheetState();
}

class _PurchaseConfirmSheetState extends State<_PurchaseConfirmSheet> {
  final DirectPurchaseRemoteDataSource _purchase =
      DirectPurchaseRemoteDataSourceImpl(ApiService());

  /// iOS / Android: paid through the platform's store; null elsewhere.
  final OrderPaymentStore? _store = OrderPaymentStore.current;

  /// The item's store product, for showing the store's localized price —
  /// what the reader is actually charged — on the button.
  ProductDetails? _storeProduct;

  bool _isPaying = false;

  bool get _isIOS => _store?.paymentMethod == CartPaymentMethod.appleIap;

  /// `/reader/purchase/preview` already prices the item for the store
  /// (`total_amount` == store price, VAT split out of it). The cart
  /// fallback's summary doesn't know the platform, so it's adjusted here.
  CartSummaryModel get _summary =>
      _store == null || ApiConstants.useDirectPurchaseApi
      ? widget.quote.summary
      : widget.quote.summary.forStoreOrder();

  @override
  void initState() {
    super.initState();
    final store = _store;
    final productId = store?.productIdOf(widget.quote.summary);
    if (store != null && productId != null) {
      store
          .loadProduct(productId)
          .then((p) {
            if (mounted && p != null) setState(() => _storeProduct = p);
          })
          .catchError((_) {});
    }
  }

  String get _payButtonText {
    if (_store == null) return AppStrings.proceedToPayment.tr();
    final label =
        (_isIOS ? AppStrings.payWithAppStore : AppStrings.payWithGooglePlay)
            .tr();
    // The store's localized price once loaded; until then (or if the
    // product can't be loaded) the backend's total.
    final price =
        _storeProduct?.price ??
        (_summary.totalAmount > 0
            ? cartMoney(_summary.totalAmount, _summary.currency)
            : null);
    return price == null ? label : '$label · $price';
  }

  /// Unlike [CheckoutOrderModel.isPaid], a missing status isn't taken as
  /// paid: a store-paid order is pending until the store payment is
  /// verified.
  static bool _isPaid(CheckoutOrderModel order) =>
      order.paymentStatus?.toLowerCase() == 'paid';

  Future<CheckoutOrderModel> _createOrder(CartPaymentMethod method) =>
      _purchase.checkout(
        type: widget.type,
        id: widget.id,
        isGift: widget.isGift,
        paymentMethod: method,
      );

  Future<void> _pay() async {
    if (_isPaying) return;
    setState(() => _isPaying = true);
    try {
      final store = _store;
      var order = await _createOrder(
        store?.paymentMethod ?? CartPaymentMethod.simulatedPayment,
      );
      // A free order (e.g. a 100% offer) comes back already paid.
      if (store != null && !_isPaid(order)) {
        order = await store.pay(order);
      }
      if (!mounted) return;
      if (store == null ? !order.isPaid : !_isPaid(order)) {
        Helpers.showError(AppStrings.paymentNotCompleted.tr());
        return;
      }
      // Close the sheet first: going back from the success screen lands on
      // the item, not on a sheet for an order that's already paid.
      Navigator.of(context).pop();
      AppNavigator.push(PaymentSuccessScreen(order: order));
    } on StorePurchaseException catch (e) {
      debugPrint('IAP buy-now failed: ${e.reason.name} ${e.message}');
      if (mounted) _onStoreFailure(e);
    } catch (e) {
      // ApiService already surfaced the error via a snackbar.
      debugPrint('Buy-now error: $e');
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  void _onStoreFailure(StorePurchaseException e) {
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
        Navigator.of(context).pop();
        AppNavigator.showSnackBar(AppStrings.orderPurchasePending.tr());
      case StorePurchaseFailure.serverRejected:
        // The store charged the reader; the purchase stays unfinished and
        // is re-sent on the next launch / Restore Purchases.
        Navigator.of(context).pop();
        AppNavigator.showSnackBar(
          (_isIOS
                  ? AppStrings.orderPaymentVerifying
                  : AppStrings.orderPaymentVerifyingAndroid)
              .tr(),
        );
      case StorePurchaseFailure.failed:
        Helpers.showError(
          (e.message?.trim().isNotEmpty ?? false)
              ? e.message!
              : AppStrings.somethingWentWrong.tr(),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.quote.items;
    return PopScope(
      // No leaving while the order / store payment is in flight.
      canPop: !_isPaying,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
                child: Text(
                  (widget.isGift
                          ? AppStrings.confirmGiftPurchase
                          : AppStrings.confirmPurchase)
                      .tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: AppDimensions.fontSizeXLarge,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  (widget.isGift
                          ? AppStrings.confirmGiftPurchaseDesc
                          : AppStrings.confirmPurchaseDesc)
                      .tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(AppDimensions.paddingMedium),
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
                          for (final item in items) ...[
                            _ItemRow(
                              item: item,
                              currency: widget.quote.summary.currency,
                            ),
                            if (item != items.last)
                              const Divider(
                                height: AppDimensions.paddingMedium,
                                color: AppColors.surfaceVariant,
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.paddingMedium),
                    OrderSummaryCard(summary: _summary),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.paddingMedium,
                  0,
                  AppDimensions.paddingMedium,
                  AppDimensions.paddingMedium,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: CustomButton(
                        text: AppStrings.cancel.tr(),
                        isOutlined: true,
                        textColor: AppColors.primary,
                        onPressed: _isPaying
                            ? null
                            : () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.paddingMedium),
                    Expanded(
                      flex: 2,
                      child: CustomButton(
                        text: _payButtonText,
                        isLoading: _isPaying,
                        onPressed: _pay,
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
                    errorBuilder: (_, _, _) => placeholder,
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

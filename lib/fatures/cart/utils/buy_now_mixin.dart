// ============================================
// FILE: lib/fatures/cart/utils/buy_now_mixin.dart
// ============================================
//
// Shared "Buy" behavior for every buy button and quick buy icon (book,
// article, issue, offer and package screens and cards). There is no cart:
// the item's quote is fetched, a confirmation sheet shows it with its
// price, and confirming pays for that one item
// (see `purchase_confirm_sheet.dart`). Guards against double-taps while
// the quote is loading; errors are already shown as a snackbar by
// `ApiService`.

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../utils/api_client.dart';
import '../../../utils/auth_gate.dart';
import '../../../utils/constants.dart';
import '../../../utils/helpers.dart';
import '../data/datasource/direct_purchase_remote_data_source.dart';
import '../data/datasource/order_payment_store.dart';
import '../data/models/cart_item_model.dart';
import '../data/models/cart_payment_method.dart';
import '../screens/widgets/purchase_confirm_sheet.dart';

mixin BuyNowStateMixin<T extends StatefulWidget> on State<T> {
  final DirectPurchaseRemoteDataSource _purchase =
      DirectPurchaseRemoteDataSourceImpl(ApiService());

  bool _buying = false;
  bool _buyingGift = false;

  /// Spinner state for the "Buy" button while its quote loads.
  bool get isBuying => _buying;

  /// Spinner state for the "Gift" button while its quote loads.
  bool get isBuyingGift => _buyingGift;

  void _setBusy(bool isGift, bool value) =>
      isGift ? _buyingGift = value : _buying = value;

  /// Gift button: the same purchase with `is_gift: true` — the reader gets
  /// a gift code instead of the item.
  Future<void> buyAsGift({required CartItemType type, required String id}) =>
      buyNow(type: type, id: id, isGift: true);

  Future<void> buyNow({
    required CartItemType type,
    required String id,
    bool isGift = false,
  }) async {
    if (_buying || _buyingGift) return;
    if (!AuthGate.requireLogin(AppStrings.loginToBuy)) return;
    setState(() => _setBusy(isGift, true));
    try {
      final store = OrderPaymentStore.current;
      final quote = await _purchase.preview(
        type: type,
        id: id,
        isGift: isGift,
        paymentMethod:
            store?.paymentMethod ?? CartPaymentMethod.simulatedPayment,
      );
      if (!mounted || quote.items.isEmpty) return;

      // iOS / Android: an item with no store product can't be paid.
      if (store != null &&
          store.productIdOf(quote.summary) == null &&
          quote.summary.totalAmount > 0) {
        final isIOS = store.paymentMethod == CartPaymentMethod.appleIap;
        Helpers.showError(
          (isIOS
                  ? AppStrings.storeOrderNotAvailable
                  : AppStrings.playOrderNotAvailable)
              .tr(),
        );
        return;
      }

      setState(() => _setBusy(isGift, false));
      await showPurchaseConfirmSheet(
        context,
        quote: quote,
        type: type,
        id: id,
        isGift: isGift,
      );
    } catch (_) {
      // ApiService already surfaced the error via a snackbar.
    } finally {
      if (mounted) setState(() => _setBusy(isGift, false));
    }
  }
}

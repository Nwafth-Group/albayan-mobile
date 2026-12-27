// ============================================
// FILE: lib/fatures/cart/screens/widgets/cart_item_card.dart
// ============================================
//
// Small pieces of an order item row (price, gift badge, type icon), shared
// by the buy-now sheet.

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../utils/constants.dart';
import '../../data/models/cart_item_model.dart';
import '../../utils/cart_format.dart';

/// Final price, with the original struck through when an offer applies.
class CartItemPrice extends StatelessWidget {
  final CartItemModel item;
  final String? currency;

  const CartItemPrice({super.key, required this.item, this.currency});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (item.hasDiscount) ...[
          Text(
            item.oldPrice.toStringAsFixed(2),
            style: const TextStyle(
              fontSize: AppDimensions.fontSizeSmall,
              color: AppColors.textLight,
              decoration: TextDecoration.lineThrough,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          cartMoney(item.newPrice, currency),
          style: const TextStyle(
            fontSize: AppDimensions.fontSizeMedium,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }
}

/// Small "Gift" pill for items bought as a gift (`is_gift`).
class CartGiftBadge extends StatelessWidget {
  const CartGiftBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.accentPale,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.card_giftcard, size: 12, color: AppColors.primary),
          const SizedBox(width: 3),
          Text(
            AppStrings.gift.tr(),
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: AppDimensions.fontSizeSmall,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

IconData cartTypeIcon(CartItemType type) {
  switch (type) {
    case CartItemType.book:
      return Icons.menu_book_outlined;
    case CartItemType.issue:
      return Icons.auto_stories_outlined;
    case CartItemType.article:
      return Icons.article_outlined;
    case CartItemType.package:
      return Icons.inventory_2_outlined;
  }
}

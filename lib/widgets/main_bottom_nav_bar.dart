// ============================================
// FILE: lib/widgets/main_bottom_nav_bar.dart
// ============================================

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../utils/constants.dart';

class _NavItemData {
  final String icon;
  final IconData fallbackIcon;
  final String labelKey;
  const _NavItemData({
    required this.icon,
    required this.fallbackIcon,
    required this.labelKey,
  });
}

final List<_NavItemData> _navItems = [
  _NavItemData(
    icon: AppImages.home,
    fallbackIcon: Icons.home_outlined,
    labelKey: AppStrings.navHome,
  ),
  const _NavItemData(
    icon: AppImages.library,
    fallbackIcon: Icons.menu_book_outlined,
    labelKey: AppStrings.navLibrary,
  ),
  const _NavItemData(
    icon: AppImages.search2,
    fallbackIcon: Icons.search_rounded,
    labelKey: AppStrings.navSearch,
  ),
  const _NavItemData(
    icon: AppImages.setting,
    fallbackIcon: Icons.settings_outlined,
    labelKey: AppStrings.navSettings,
  ),
];

class MainBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const MainBottomNavBar({
    Key? key,
    required this.selectedIndex,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // On devices with a home indicator (iPhone X+, gesture-nav Android) the
    // pill tucks into the top of that inset, just clearing the indicator,
    // instead of stacking SafeArea + extra margins below it.
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final bottom = inset > 20 ? inset - 12 : 12.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.cardColor,
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(_navItems.length, (i) {
            final isSelected = i == selectedIndex;
            final chip = _NavChip(
              item: _navItems[i],
              isSelected: isSelected,
              onTap: () => onTap(i),
            );
            return isSelected ? Expanded(child: chip) : chip;
          }),
        ),
      ),
    );
  }
}

class _NavChip extends StatelessWidget {
  final _NavItemData item;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavChip({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        height: 48,
        padding: isSelected
            ? const EdgeInsets.symmetric(horizontal: 18)
            : const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        alignment: Alignment.center,
        child: isSelected
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _icon(color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    item.labelKey.tr(),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              )
            : _icon(color: AppColors.primary, size: 24),
      ),
    );
  }

  Widget _icon({required Color color, required double size}) {
    return Image.asset(
      item.icon,
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      errorBuilder: (_, __, ___) =>
          Icon(item.fallbackIcon, color: color, size: size),
    );
  }
}

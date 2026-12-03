// ============================================
// FILE: lib/fatures/library/screens/widgets/library_section_card.dart
// ============================================

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../utils/constants.dart';
import '../../data/models/library_section_model.dart';

class LibrarySectionCard extends StatelessWidget {
  final LibrarySectionModel section;

  /// Cards alternate between the two surface tones down the grid.
  final Color color;

  final VoidCallback? onTap;

  const LibrarySectionCard({
    super.key,
    required this.section,
    required this.color,
    this.onTap,
  });

  IconData get _icon {
    switch (section.type) {
      case LibrarySectionType.books:
        return Icons.menu_book_rounded;
      case LibrarySectionType.documents:
        return Icons.description_outlined;
      case LibrarySectionType.magazine:
        return Icons.auto_stories_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.white.withOpacity(0.7),
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusMedium),
                    ),
                    child: Icon(_icon, color: AppColors.primary, size: 22),
                  ),
                  const Spacer(),
                  // Mirrors automatically in RTL (matchTextDirection).
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textLight,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                section.titleKey.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: AppDimensions.fontSizeLarge,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                section.countKey.tr(namedArgs: {'count': '${section.count}'}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: AppDimensions.fontSizeSmall + 1,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

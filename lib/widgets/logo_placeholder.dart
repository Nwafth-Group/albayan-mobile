// ============================================
// FILE: lib/widgets/logo_placeholder.dart
// ============================================
import 'package:flutter/material.dart';

import '../utils/constants.dart';

/// Fallback cover for content without an image (or whose image fails to
/// load): the Al-Bayan logo centred on the neutral surface colour.
/// Scales with the space it is given, so it works for thumbnails and heroes.
class LogoPlaceholder extends StatelessWidget {
  const LogoPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceVariant,
      alignment: Alignment.center,
      child: FractionallySizedBox(
        widthFactor: 0.6,
        heightFactor: 0.6,
        child: Image.asset(AppImages.logo, fit: BoxFit.contain),
      ),
    );
  }
}

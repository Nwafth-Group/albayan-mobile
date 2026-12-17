// ============================================
// FILE: lib/utils/image_decode.dart
// ============================================
//
// Network images come at full size (article photos are 770px, banners up to
// 1500px). Decoding them at the size they're drawn keeps lists light on
// memory and smooth to scroll: pass the result as `cacheWidth`.

import 'package:flutter/widgets.dart';

/// Pixel width to decode an image drawn [logicalWidth] wide.
int decodeWidth(BuildContext context, double logicalWidth) =>
    (logicalWidth * MediaQuery.devicePixelRatioOf(context)).round();

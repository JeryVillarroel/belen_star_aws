import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:belen_star/core/theme/photo_metrics.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/widgets/photo_frame.dart';

/// Photo of a case inside a [PhotoFrame], or its placeholder when the URL is
/// null or fails (Req 8.6). The frame is [height] tall and as wide as the
/// parent allows.
class CasePhoto extends StatelessWidget {
  const CasePhoto({
    super.key,
    required this.photoUrl,
    this.height = 160,
    this.fit = BoxFit.cover,
    this.initial,
  });

  final String? photoUrl;
  final double height;

  /// How the photo is inscribed in its box.
  final BoxFit fit;

  /// Name initial shown in the placeholder instead of the person icon.
  final String? initial;

  @override
  Widget build(BuildContext context) {
    return EnsureAppTokens(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: PhotoFrame(photoUrl: photoUrl, fit: fit, initial: initial),
      ),
    );
  }
}

/// Shared 4:3 photo box: [width] wide, `min(width * 0.75, maxHeight)` tall,
/// always [BoxFit.contain] so the photo is neither stretched nor cropped
/// (Req 20.1, 20.2). When [maxHeight] binds, the box is narrowed to
/// `maxHeight / 0.75` and centered, so the frame keeps its 4:3 proportion.
class CasePhotoBox extends StatelessWidget {
  const CasePhotoBox({
    super.key,
    required this.photoUrl,
    required this.width,
    this.maxHeight = kPortalPhotoMaxHeight,
    this.initial,
  });

  final String? photoUrl;
  final double width;
  final double maxHeight;
  final String? initial;

  /// Height of the box for a given [width] and [maxHeight].
  static double heightFor(double width, double maxHeight) =>
      math.min(width * kPortalPhotoAspect, maxHeight);

  @override
  Widget build(BuildContext context) {
    final double height = heightFor(width, maxHeight);
    final double boxWidth = math.min(width, maxHeight / kPortalPhotoAspect);
    return SizedBox(
      width: width,
      child: Center(
        child: SizedBox(
          width: boxWidth,
          child: CasePhoto(
            photoUrl: photoUrl,
            height: height,
            fit: BoxFit.contain,
            initial: initial,
          ),
        ),
      ),
    );
  }
}

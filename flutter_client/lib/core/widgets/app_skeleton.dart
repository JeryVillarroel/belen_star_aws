import 'package:flutter/material.dart';

import '../layout/motion.dart';
import '../theme/app_tokens.dart';

/// Re-themes [SkeletonBox]/[SkeletonList] with the [AppTokens] shimmer tones.
///
/// `motion.dart` reads `surfaceContainerHighest` and `surfaceContainerHigh`
/// from the color scheme; this scope maps them to `skeletonBase` and
/// `skeletonHighlight` for its subtree only.
class SkeletonTheme extends StatelessWidget {
  const SkeletonTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          surfaceContainerHighest: tokens.skeletonBase,
          surfaceContainerHigh: tokens.skeletonHighlight,
        ),
      ),
      child: child,
    );
  }
}

/// [SkeletonBox] with token colors.
class AppSkeletonBox extends StatelessWidget {
  const AppSkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius = AppTokens.radius8,
  });

  final double? width;
  final double height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => SkeletonTheme(
    child: SkeletonBox(
      width: width,
      height: height,
      borderRadius: borderRadius,
    ),
  );
}

/// [SkeletonList] with token colors.
class AppSkeletonList extends StatelessWidget {
  const AppSkeletonList({super.key, this.count = 3, this.itemHeight = 96});

  final int count;
  final double itemHeight;

  @override
  Widget build(BuildContext context) => SkeletonTheme(
    child: SkeletonList(count: count, itemHeight: itemHeight),
  );
}

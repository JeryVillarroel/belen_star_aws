import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Maximum width of continuous text content, in logical pixels.
const double kContinuousTextMaxWidth = 720;

/// Vertical spacing between sections.
const double kSectionSpacing = AppTokens.space24;

/// Title with optional subtitle and trailing action, using token spacing.
///
/// Colors and text styles come from [AppTokens] and the ambient [Theme].
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.padding = EdgeInsetsDirectional.zero,
    this.titleStyle,
  });

  final String title;
  final String? subtitle;

  /// Optional widget shown at the end of the row (for example a button).
  final Widget? action;

  final EdgeInsetsGeometry padding;

  /// Overrides the default [AppTokens.subtitle]-based title style.
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    final heading = Semantics(
      header: true,
      child: Text(title, style: titleStyle ?? tokens.subtitle),
    );

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                heading,
                if (subtitle != null) ...[
                  const SizedBox(height: AppTokens.space4),
                  Text(subtitle!, style: tokens.caption),
                ],
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: AppTokens.space16),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Page-level header: [SectionHeader] with the larger title style, 24 px
/// spacing below, and content capped at [kContinuousTextMaxWidth].
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.maxWidth = kContinuousTextMaxWidth,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  /// Content width cap. Pass [double.infinity] to disable.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SectionHeader(
          title: title,
          subtitle: subtitle,
          action: action,
          titleStyle: tokens.title,
          padding: const EdgeInsetsDirectional.only(bottom: AppTokens.space24),
        ),
      ),
    );
  }
}

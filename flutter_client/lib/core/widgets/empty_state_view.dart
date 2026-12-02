import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Centered icon, title, optional description and optional action, shown
/// when a list or screen has nothing to display.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.title,
    this.icon = Icons.inbox_outlined,
    this.description,
    this.action,
  });

  final String title;
  final IconData icon;
  final String? description;

  /// Optional action, for example a button.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: AppTokens.padding24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  icon,
                  size: 48,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppTokens.space16),
              Text(title, textAlign: TextAlign.center, style: tokens.subtitle),
              if (description != null) ...[
                const SizedBox(height: AppTokens.space8),
                Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: tokens.body.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppTokens.space24),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

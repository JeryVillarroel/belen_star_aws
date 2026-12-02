import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../layout/breakpoints.dart';
import '../network/failure.dart';
import '../theme/app_tokens.dart';

/// Error message with a retry button. The message is announced as a live
/// region. The retry target is at least 44 px high in compact width and
/// 40 px otherwise.
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    required this.onRetry,
    this.title,
    this.retryKey,
    this.retryLabel,
  });

  /// Uses the user-facing [Failure.message].
  ErrorStateView.failure({
    Key? key,
    required Failure failure,
    required VoidCallback onRetry,
    String? title,
  }) : this(key: key, message: failure.message, onRetry: onRetry, title: title);

  final String message;
  final VoidCallback onRetry;

  /// Defaults to the localized generic error title.
  final String? title;

  /// Optional key of the retry button, for callers that must keep a key.
  final Key? retryKey;

  /// Defaults to the localized retry label.
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    final l10n = AppLocalizations.of(context)!;
    final compact =
        Breakpoint.of(MediaQuery.sizeOf(context).width) == Breakpoint.compact;
    final minHeight = compact ? 44.0 : 40.0;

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
                  Icons.error_outline,
                  size: 48,
                  color: theme.colorScheme.error,
                ),
              ),
              const SizedBox(height: AppTokens.space16),
              Semantics(
                liveRegion: true,
                container: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title ?? l10n.commonError,
                      textAlign: TextAlign.center,
                      style: tokens.subtitle,
                    ),
                    const SizedBox(height: AppTokens.space8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: tokens.body.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.space24),
              FilledButton.icon(
                key: retryKey,
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  minimumSize: Size(minHeight, minHeight),
                ),
                icon: const Icon(Icons.refresh),
                label: Text(retryLabel ?? l10n.actionRetry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

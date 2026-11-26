import 'package:flutter/material.dart';

import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Localized label of a case status wire value; unknown values are shown as is.
String caseStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      'ACTIVO' => l10n.casesStatusActivo,
      'EN_INVESTIGACION' => l10n.casesStatusEnInvestigacion,
      'ENCONTRADO' => l10n.casesStatusEncontrado,
      'CERRADO' => l10n.casesStatusCerrado,
      _ => status,
    };

String publishStatusLabel(AppLocalizations l10n, PublishStatus s) =>
    switch (s) {
      PublishStatus.success => l10n.casesPublishSuccess,
      PublishStatus.failed => l10n.casesPublishFailed,
      PublishStatus.notConfigured => l10n.casesPublishNotConfigured,
      PublishStatus.unknown => l10n.casesPublishUnknown,
    };

String policeStatusLabel(AppLocalizations l10n, String s) => switch (s) {
      'NO_REPORTADO' => l10n.casesPoliceNoReportado,
      'EN_TRAMITE' => l10n.casesPoliceEnTramite,
      'REGISTRADO' => l10n.casesPoliceRegistrado,
      _ => s,
    };

/// Maps a validator error code to a localized message.
String validationMessage(AppLocalizations l10n, String code) => switch (code) {
      ValidationCode.required => l10n.casesErrRequired,
      ValidationCode.tooLong => l10n.casesErrTooLong,
      ValidationCode.tooShort => l10n.casesErrTooShort,
      ValidationCode.outOfRange => l10n.casesErrOutOfRange,
      ValidationCode.inFuture => l10n.casesErrInFuture,
      ValidationCode.tooMany => l10n.casesErrTooMany,
      ValidationCode.itemInvalid => l10n.casesErrItemInvalid,
      _ => l10n.casesErrInvalidFormat,
    };

/// Timestamp in the browser's local time zone with the UTC value on hover
/// (Req 9.8).
class LocalTimeText extends StatelessWidget {
  const LocalTimeText(this.instant, {super.key, this.style});

  final DateTime instant;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final t = timeDisplay(instant);
    return Tooltip(
      message: t.utcIso,
      child: Text(t.local, style: style),
    );
  }
}

/// Fade and slide-in of list items with a capped stagger (Req 3.7).
class StaggeredItem extends StatelessWidget {
  const StaggeredItem({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    final delay = staggerDelay(index).inMilliseconds;
    final total = delay + kStaggerItemDuration.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 12), child: child),
      ),
      child: child,
    );
  }
}

/// Animated placeholder shown while a screen loads (Req 3.8).
class LoadingSkeleton extends StatelessWidget {
  const LoadingSkeleton({super.key, this.lines = 4});

  final int lines;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12);
    final bars = Column(
      children: [
        for (var i = 0; i < lines; i++)
          Container(
            height: 56,
            margin: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(8)),
          ),
      ],
    );
    if (reduceMotion(context)) return bars;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.4, end: 1),
      duration: const Duration(milliseconds: 800),
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: bars,
    );
  }
}

/// Message with a retry action.
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: Text(l10n.actionRetry)),
        ],
      ),
    );
  }
}

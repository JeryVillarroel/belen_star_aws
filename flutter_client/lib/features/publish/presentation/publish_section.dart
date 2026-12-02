import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/features/publish/bloc/publish_bloc.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Opens or downloads a URL (wired by the host; no URL launcher dependency here).
typedef UrlAction = void Function(String url);

/// Poster, report, publish, and retry actions for one case (Req 14).
/// Requires a [PublishBloc] above it.
class PublishSection extends StatelessWidget {
  const PublishSection({
    super.key,
    required this.capabilities,
    required this.onOpenUrl,
    required this.onDownloadUrl,
  });

  final CaseCapabilities capabilities;
  final UrlAction onOpenUrl;
  final UrlAction onDownloadUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<PublishBloc, PublishState>(
      builder: (context, s) {
        final bloc = context.read<PublishBloc>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (capabilities.canPosterReport) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    key: const Key('poster-action'),
                    onPressed: s.posterPhase == AsyncPhase.loading
                        ? null
                        : () => bloc.add(const PosterRequested()),
                    child: Text(l10n.publishPosterAction),
                  ),
                  FilledButton(
                    key: const Key('report-action'),
                    onPressed: s.reportPhase == AsyncPhase.loading
                        ? null
                        : () => bloc.add(const ReportRequested()),
                    child: Text(l10n.publishReportAction),
                  ),
                ],
              ),
              _AsyncBlock(
                prefix: 'poster',
                phase: s.posterPhase,
                error: s.posterError,
                onRetry: () => bloc.add(const PosterRequested()),
                child: s.poster == null
                    ? null
                    : _PosterView(
                        url: s.poster!.posterUrl,
                        onOpen: onOpenUrl,
                        onDownload: onDownloadUrl,
                      ),
              ),
              _AsyncBlock(
                prefix: 'report',
                phase: s.reportPhase,
                error: s.reportError,
                onRetry: () => bloc.add(const ReportRequested()),
                child: s.report == null
                    ? null
                    : _ReportView(
                        report: s.report!,
                        onOpen: onOpenUrl,
                        onDownload: onDownloadUrl,
                      ),
              ),
            ],
            if (capabilities.canPublish && !s.publishHidden)
              _ChannelPicker(
                busy: s.publishing,
                onSubmit: (c) => bloc.add(PublishSubmitted(c)),
              ),
            if (s.conflict)
              Text(l10n.publishConflict, key: const Key('publish-conflict')),
            if (s.failure != null)
              Text(
                _failureText(l10n, s.failure!),
                key: const Key('publish-failure'),
              ),
            if (s.results.isNotEmpty)
              for (final r in s.results.values)
                _ResultTile(
                  result: r,
                  retrying: s.retrying.contains(r.channel),
                  showRetry:
                      !s.publishHidden && capabilities.canRetry(r.status.wire),
                  onRetry: () => bloc.add(RetryRequested(r.channel)),
                ),
          ],
        );
      },
    );
  }
}

String _failureText(AppLocalizations l10n, Failure f) =>
    f is TimeoutFailure ? l10n.publishTimeout : f.message;

class _AsyncBlock extends StatelessWidget {
  const _AsyncBlock({
    required this.prefix,
    required this.phase,
    required this.error,
    required this.onRetry,
    required this.child,
  });

  final String prefix;
  final AsyncPhase phase;
  final StepError? error;
  final VoidCallback onRetry;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    switch (phase) {
      case AsyncPhase.idle:
        return const SizedBox.shrink();
      case AsyncPhase.loading:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text(l10n.publishGenerating, key: Key('$prefix-progress')),
            ],
          ),
        );
      case AsyncPhase.error:
        final e = error!;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.message, key: Key('$prefix-error')),
              if (e.step != null)
                Text(l10n.publishErrorStep(e.step!), key: Key('$prefix-step')),
              TextButton(
                key: Key('$prefix-retry'),
                onPressed: onRetry,
                child: Text(l10n.publishRetryChannel),
              ),
            ],
          ),
        );
      case AsyncPhase.ready:
        return child ?? const SizedBox.shrink();
    }
  }
}

class _UrlButtons extends StatelessWidget {
  const _UrlButtons({
    required this.url,
    required this.onOpen,
    required this.onDownload,
  });
  final String url;
  final UrlAction onOpen;
  final UrlAction onDownload;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 8,
      children: [
        OutlinedButton(
          onPressed: () => onDownload(url),
          child: Text(l10n.publishDownload),
        ),
        OutlinedButton(
          onPressed: () => onOpen(url),
          child: Text(l10n.publishOpen),
        ),
      ],
    );
  }
}

class _PosterView extends StatelessWidget {
  const _PosterView({
    required this.url,
    required this.onOpen,
    required this.onDownload,
  });
  final String url;
  final UrlAction onOpen;
  final UrlAction onDownload;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // The image is shown as returned (QR included); nothing is drawn on it.
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 480),
        child: Image.network(url, key: const Key('poster-image')),
      ),
      _UrlButtons(url: url, onOpen: onOpen, onDownload: onDownload),
    ],
  );
}

class _ReportView extends StatelessWidget {
  const _ReportView({
    required this.report,
    required this.onOpen,
    required this.onDownload,
  });
  final ReportResult report;
  final UrlAction onOpen;
  final UrlAction onDownload;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.publishReportPages(report.pages),
          key: const Key('report-pages'),
        ),
        Text(
          l10n.publishReportSightings(report.sightingsCount),
          key: const Key('report-sightings'),
        ),
        Text(
          l10n.publishReportWarnings(report.warnings),
          key: const Key('report-warnings'),
        ),
        _UrlButtons(
          url: report.reportUrl,
          onOpen: onOpen,
          onDownload: onDownload,
        ),
      ],
    );
  }
}

/// Channels offered in the picker. [Channel.tiktok] stays in the model,
/// results and validation but is not selectable here (Req 20.17-20.21).
const List<Channel> visibleChannels = [Channel.facebook, Channel.whatsapp];

/// Capitalized display name for a channel.
String channelLabel(Channel c) => switch (c) {
  Channel.facebook => 'Facebook',
  Channel.whatsapp => 'WhatsApp',
  Channel.tiktok => 'Tiktok',
};

class _ChannelPicker extends StatefulWidget {
  const _ChannelPicker({required this.busy, required this.onSubmit});
  final bool busy;
  final void Function(List<Channel>) onSubmit;

  @override
  State<_ChannelPicker> createState() => _ChannelPickerState();
}

class _ChannelPickerState extends State<_ChannelPicker> {
  final Set<Channel> _selected = {};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final valid = isValidChannelSelection(_selected.map((c) => c.name));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.publishChannelsTitle,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(l10n.publishChannelsHint),
        for (final c in visibleChannels)
          SwitchListTile(
            key: Key('channel-${c.name}'),
            contentPadding: EdgeInsets.zero,
            title: Text(channelLabel(c)),
            value: _selected.contains(c),
            onChanged: (v) =>
                setState(() => v ? _selected.add(c) : _selected.remove(c)),
          ),
        FilledButton(
          key: const Key('publish-submit'),
          onPressed: valid && !widget.busy
              ? () => widget.onSubmit(_selected.toList())
              : null,
          child: Text(l10n.publishSubmit),
        ),
      ],
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.result,
    required this.retrying,
    required this.showRetry,
    required this.onRetry,
  });

  final PublishResult result;
  final bool retrying;
  final bool showRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      key: Key('result-${result.channel.name}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.channel.name,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Text(publishStatusLabel(l10n, result.status)),
          if (result.reason != null)
            Text(l10n.publishFieldReason(result.reason!)),
          if (result.step != null) Text(l10n.publishFieldStep(result.step!)),
          if (result.message != null)
            Text(l10n.publishFieldMessage(result.message!)),
          if (result.timestamp != null) LocalTimeText(result.timestamp!),
          if (showRetry)
            TextButton(
              key: Key('retry-${result.channel.name}'),
              onPressed: retrying ? null : onRetry,
              child: Text(l10n.publishRetryChannel),
            ),
        ],
      ),
    );
  }
}

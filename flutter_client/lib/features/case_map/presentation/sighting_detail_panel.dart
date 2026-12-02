import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/util/media_kind.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/core/widgets/app_snack_bar.dart';
import 'package:belen_star/features/sightings/presentation/sighting_list_view.dart'
    show sightingScoreText, sightingMediaStatusText;
import 'package:belen_star/l10n/app_localizations.dart';

/// Full description of a sighting, or the "no description" text when empty
/// (Req 4.2, 4.3). Never truncates.
String sightingDetailDescriptionText(AppLocalizations l, String description) =>
    description.isEmpty ? l.sightingsNoDescription : description;

/// Match score text, or the not-available statement (Req 4.4).
String sightingDetailScoreText(AppLocalizations l, double? score) =>
    sightingScoreText(l, score);

/// Coordinates with five decimal places (Req 4.6).
String sightingDetailCoordinatesText(
  AppLocalizations l,
  double lat,
  double lon,
) => l.sightingsCoordinates(lat.toStringAsFixed(5), lon.toStringAsFixed(5));

/// The address to display, or null when it is missing or empty (Req 4.7).
String? sightingDetailAddressText(String? address) =>
    (address == null || address.isEmpty) ? null : address;

/// Reporter name, or the "name not provided" text when null or empty
/// (Req 5.2, 5.3).
String sightingDetailNameText(AppLocalizations l, String? name) =>
    (name == null || name.isEmpty) ? l.sightingDetailNameNotProvided : name;

/// Report date display (local text and UTC ISO tooltip), or null when the
/// report date is missing (Req 5.4, 5.5, 5.6).
TimeDisplay? sightingDetailReportDate(DateTime? reportedAt) =>
    reportedAt == null ? null : timeDisplay(reportedAt);

/// Copies [text] to the clipboard.
typedef SightingCopyCallback = Future<void> Function(String text);

Future<void> _defaultCopy(String text) =>
    Clipboard.setData(ClipboardData(text: text));

/// Opens a video [url] outside the app. Returns whether it was opened.
typedef SightingVideoLauncher = Future<bool> Function(Uri url);

Future<bool> _defaultLaunchVideo(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Media items with a non-empty url, in API order (Req 7.2, 7.9).
List<SightingMedia> sightingDetailVisibleMedia(List<SightingMedia> media) => [
  for (final m in media)
    if (m.url.isNotEmpty) m,
];

/// Phone to display, or null when empty (Req 6.2).
String? sightingDetailPhoneText(String? phone) =>
    (phone == null || phone.isEmpty) ? null : phone;

/// Email to display, or null when empty (Req 6.3).
String? sightingDetailEmailText(String? email) =>
    (email == null || email.isEmpty) ? null : email;

/// True when neither phone nor email is available (Req 6.4).
bool sightingDetailContactIsEmpty(String? phone, String? email) =>
    sightingDetailPhoneText(phone) == null &&
    sightingDetailEmailText(email) == null;

/// Copies [value] via [copy] and shows the confirmation only on success
/// (Req 6.5, 6.6). Clipboard errors are suppressed without confirmation.
/// Returns whether the value was copied.
Future<bool> copySightingContactValue({
  required String value,
  required SightingCopyCallback copy,
  required ScaffoldMessengerState? messenger,
  required String confirmation,
}) async {
  try {
    await copy(value);
  } catch (_) {
    return false;
  }
  showFeedbackSnackBar(messenger, confirmation);
  return true;
}

/// Detail panel of the selected sighting, shown below the map. Stateless: the
/// caller resolves the sighting and handles [onClose].
class SightingDetailPanel extends StatelessWidget {
  const SightingDetailPanel({
    super.key,
    required this.sighting,
    required this.onClose,
    this.onCopy,
    this.onLaunchVideo,
  });

  final Sighting sighting;
  final VoidCallback onClose;

  /// Opens a video url. Defaults to [launchUrl] in an external application;
  /// injectable for tests.
  final SightingVideoLauncher? onLaunchVideo;

  /// Writes a contact value to the clipboard. Defaults to [Clipboard.setData];
  /// injectable for tests. A thrown error suppresses the confirmation.
  final SightingCopyCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return EnsureAppTokens(
      child: Card(
        key: const Key('sighting-detail-panel'),
        margin: const EdgeInsets.only(top: AppTokens.space8),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      header: true,
                      child: Text(
                        l.sightingDetailTitle,
                        key: const Key('sighting-detail-title'),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('sighting-detail-close'),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    tooltip: l.sightingDetailClose,
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space8),
              _SightingFactsSection(sighting: sighting),
              const SizedBox(height: AppTokens.space12),
              _ReporterSection(sighting: sighting),
              const SizedBox(height: AppTokens.space12),
              _ContactSection(sighting: sighting, onCopy: onCopy),
              const SizedBox(height: AppTokens.space12),
              _MediaSection(sighting: sighting, onLaunchVideo: onLaunchVideo),
            ],
          ),
        ),
      ),
    );
  }
}

class _SightingFactsSection extends StatelessWidget {
  const _SightingFactsSection({required this.sighting});

  final Sighting sighting;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final tokens = Theme.of(context).extension<AppTokens>();
    final accent = tokens?.matchAccent ?? theme.colorScheme.primary;
    final time = timeDisplay(sighting.effectiveTime);
    final address = sightingDetailAddressText(sighting.address);
    return Column(
      key: const Key('sighting-detail-facts'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: AppTokens.space8,
          runSpacing: AppTokens.space4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Tooltip(
              message: time.utcIso,
              child: Text(
                time.local,
                key: const Key('sighting-detail-time'),
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (sighting.likelyMatch)
              Chip(
                key: const Key('sighting-detail-likely-match'),
                avatar: Icon(Icons.verified, size: 18, color: accent),
                label: Text(l.sightingsLikelyMatch),
                side: BorderSide(color: accent),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.space4),
        Text(
          sightingDetailDescriptionText(l, sighting.description),
          key: const Key('sighting-detail-description'),
        ),
        const SizedBox(height: AppTokens.space4),
        Text(
          sightingDetailScoreText(l, sighting.matchScore),
          key: const Key('sighting-detail-score'),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          sightingDetailCoordinatesText(l, sighting.lat, sighting.lon),
          key: const Key('sighting-detail-coordinates'),
        ),
        if (address != null)
          Text(address, key: const Key('sighting-detail-address')),
      ],
    );
  }
}

/// Who reported the sighting and when the report was made (Req 5).
class _ReporterSection extends StatelessWidget {
  const _ReporterSection({required this.sighting});

  final Sighting sighting;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final reportDate = sightingDetailReportDate(sighting.reportedAt);
    return Column(
      key: const Key('sighting-detail-reporter'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l.sightingDetailReporterSection,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: AppTokens.space4),
        Text(
          sightingDetailNameText(l, sighting.reporter.name),
          key: const Key('sighting-detail-reporter-name'),
        ),
        const SizedBox(height: AppTokens.space4),
        Text(
          l.sightingDetailReportDateLabel,
          key: const Key('sighting-detail-report-date-label'),
          style: theme.textTheme.labelMedium,
        ),
        if (reportDate == null)
          Text(
            l.sightingDetailReportDateNA,
            key: const Key('sighting-detail-report-date'),
          )
        else
          Tooltip(
            message: reportDate.utcIso,
            child: Text(
              reportDate.local,
              key: const Key('sighting-detail-report-date'),
            ),
          ),
      ],
    );
  }
}

/// Reporter's phone and email, selectable and copyable (Req 6).
class _ContactSection extends StatelessWidget {
  const _ContactSection({required this.sighting, this.onCopy});

  final Sighting sighting;
  final SightingCopyCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final phone = sightingDetailPhoneText(sighting.reporter.phone);
    final email = sightingDetailEmailText(sighting.reporter.email);
    return Column(
      key: const Key('sighting-detail-contact'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l.sightingDetailContactSection,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: AppTokens.space4),
        if (phone == null && email == null)
          Text(
            l.sightingDetailContactNA,
            key: const Key('sighting-detail-contact-na'),
          ),
        if (phone != null)
          _ContactRow(
            valueKey: const Key('sighting-detail-phone'),
            copyKey: const Key('sighting-detail-copy-phone'),
            value: phone,
            tooltip: l.sightingDetailCopyPhone,
            onCopy: onCopy,
          ),
        if (email != null)
          _ContactRow(
            valueKey: const Key('sighting-detail-email'),
            copyKey: const Key('sighting-detail-copy-email'),
            value: email,
            tooltip: l.sightingDetailCopyEmail,
            onCopy: onCopy,
          ),
      ],
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.valueKey,
    required this.copyKey,
    required this.value,
    required this.tooltip,
    this.onCopy,
  });

  final Key valueKey;
  final Key copyKey;
  final String value;
  final String tooltip;
  final SightingCopyCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Row(
      children: <Widget>[
        Expanded(child: SelectableText(value, key: valueKey)),
        IconButton(
          key: copyKey,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          tooltip: tooltip,
          icon: const Icon(Icons.copy),
          onPressed: () => copySightingContactValue(
            value: value,
            copy: onCopy ?? _defaultCopy,
            messenger: ScaffoldMessenger.maybeOf(context),
            confirmation: l.sightingDetailCopied,
          ),
        ),
      ],
    );
  }
}

/// Photos and videos attached to the report (Req 7).
class _MediaSection extends StatelessWidget {
  const _MediaSection({required this.sighting, this.onLaunchVideo});

  final Sighting sighting;
  final SightingVideoLauncher? onLaunchVideo;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final items = sightingDetailVisibleMedia(sighting.media);
    return Column(
      key: const Key('sighting-detail-media'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l.sightingDetailMediaSection,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: AppTokens.space4),
        if (items.isEmpty)
          Text(
            l.sightingDetailNoMedia,
            key: const Key('sighting-detail-media-empty'),
          )
        else
          Wrap(
            spacing: AppTokens.space8,
            runSpacing: AppTokens.space8,
            children: <Widget>[
              for (var i = 0; i < items.length; i++)
                _MediaItem(
                  key: Key('sighting-detail-media-$i'),
                  media: items[i],
                  index: i + 1,
                  total: items.length,
                  onLaunchVideo: onLaunchVideo,
                ),
            ],
          ),
      ],
    );
  }
}

class _MediaItem extends StatelessWidget {
  const _MediaItem({
    super.key,
    required this.media,
    required this.index,
    required this.total,
    this.onLaunchVideo,
  });

  final SightingMedia media;
  final int index;
  final int total;
  final SightingVideoLauncher? onLaunchVideo;

  static const double _size = 96;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final isVideo = isVideoMedia(media.url);
    final label = isVideo
        ? l.sightingDetailVideoLabel(index, total)
        : l.sightingDetailPhotoLabel(index, total);
    final status = sightingMediaStatusText(l, media.status);
    return Semantics(
      label: label,
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _size + AppTokens.space24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (isVideo)
              _VideoTile(
                url: media.url,
                tooltip: l.sightingDetailOpenVideo,
                onLaunchVideo: onLaunchVideo,
              )
            else
              _PhotoTile(url: media.url),
            if (status != null)
              Text(
                status,
                key: const Key('sighting-detail-media-status'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

class _BrokenImage extends StatelessWidget {
  const _BrokenImage();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: _MediaItem._size,
    height: _MediaItem._size,
    child: Center(
      child: Icon(Icons.broken_image, key: Key('sighting-detail-broken-image')),
    ),
  );
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return InkWell(
      key: const Key('sighting-detail-photo-thumb'),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) =>
            _PhotoDialog(url: url, closeLabel: l.sightingDetailClosePhoto),
      ),
      child: SizedBox(
        width: _MediaItem._size,
        height: _MediaItem._size,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _BrokenImage(),
        ),
      ),
    );
  }
}

class _PhotoDialog extends StatelessWidget {
  const _PhotoDialog({required this.url, required this.closeLabel});

  final String url;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('sighting-detail-photo-dialog'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          IconButton(
            key: const Key('sighting-detail-photo-close'),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            tooltip: closeLabel,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Flexible(
            child: InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const _BrokenImage(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({
    required this.url,
    required this.tooltip,
    this.onLaunchVideo,
  });

  final String url;
  final String tooltip;
  final SightingVideoLauncher? onLaunchVideo;

  Future<void> _open() async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await (onLaunchVideo ?? _defaultLaunchVideo)(uri);
    } catch (_) {
      // The video could not be opened; nothing else to do.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Icon(Icons.videocam, key: Key('sighting-detail-video-icon')),
        IconButton(
          key: const Key('sighting-detail-open-video'),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          tooltip: tooltip,
          icon: const Icon(Icons.open_in_new),
          onPressed: _open,
        ),
      ],
    );
  }
}

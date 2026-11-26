import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';

enum Channel {
  facebook,
  whatsapp,
  tiktok;

  static Channel? tryParse(Object? v) {
    if (v is! String) return null;
    for (final c in Channel.values) {
      if (c.name == v.toLowerCase()) return c;
    }
    return null;
  }
}

enum PublishStatus {
  success('success'),
  failed('failed'),
  notConfigured('not_configured'),
  unknown('unknown');

  const PublishStatus(this.wire);

  final String wire;

  static PublishStatus parse(Object? v) {
    for (final s in PublishStatus.values) {
      if (s.wire == v) return s;
    }
    return PublishStatus.unknown;
  }
}

/// Result of publishing one case to one channel (Requirement 14.7).
class PublishResult extends Equatable {
  const PublishResult({
    required this.channel,
    required this.status,
    this.reason,
    this.step,
    this.message,
    this.timestamp,
  });

  /// Returns `null` when no valid channel is in [json] or in [channel].
  static PublishResult? tryFromJson(Map<String, dynamic> json,
      {Channel? channel}) {
    final ch = Channel.tryParse(json['channel']) ?? channel;
    if (ch == null) return null;
    return PublishResult(
      channel: ch,
      status: PublishStatus.parse(json['status']),
      reason: strOrNull(json['reason']),
      step: strOrNull(json['step']),
      message: strOrNull(json['message']),
      timestamp: dateOrNull(json['attemptedAt'] ?? json['timestamp']),
    );
  }

  final Channel channel;
  final PublishStatus status;
  final String? reason;
  final String? step;
  final String? message;
  final DateTime? timestamp;

  bool get failed => status == PublishStatus.failed;

  Map<String, dynamic> toJson() => compact({
        'channel': channel.name,
        'status': status.wire,
        'reason': reason,
        'step': step,
        'message': message,
        'attemptedAt': isoOrNull(timestamp),
      });

  @override
  List<Object?> get props =>
      [channel, status, reason, step, message, timestamp];
}

/// Parses `publishResults` (map keyed by channel). Unknown keys are ignored.
Map<Channel, PublishResult> parsePublishResults(Object? v) {
  final out = <Channel, PublishResult>{};
  for (final e in asMap(v).entries) {
    final ch = Channel.tryParse(e.key);
    if (ch == null) continue;
    final r = PublishResult.tryFromJson(asMap(e.value), channel: ch);
    if (r != null) out[ch] = r;
  }
  return out;
}

Map<String, dynamic> publishResultsToJson(Map<Channel, PublishResult> m) => {
      for (final e in m.entries) e.key.name: e.value.toJson(),
    };

/// Result of `GET /cases/{caseId}/report` (Requirement 14.2).
class ReportResult extends Equatable {
  const ReportResult({
    required this.reportKey,
    required this.reportUrl,
    required this.expiresInSeconds,
    required this.sightingsCount,
    required this.pages,
    required this.warnings,
  });

  factory ReportResult.fromJson(Map<String, dynamic> json) => ReportResult(
        reportKey: str(json['reportKey']),
        reportUrl: str(json['reportUrl']),
        expiresInSeconds: intOr(json['expiresInSeconds']),
        sightingsCount: intOr(json['sightingsCount']),
        pages: intOr(json['pages']),
        warnings: intOr(json['warnings']),
      );

  final String reportKey;
  final String reportUrl;
  final int expiresInSeconds;
  final int sightingsCount;
  final int pages;
  final int warnings;

  Map<String, dynamic> toJson() => {
        'reportKey': reportKey,
        'reportUrl': reportUrl,
        'expiresInSeconds': expiresInSeconds,
        'sightingsCount': sightingsCount,
        'pages': pages,
        'warnings': warnings,
      };

  @override
  List<Object?> get props =>
      [reportKey, reportUrl, expiresInSeconds, sightingsCount, pages, warnings];
}

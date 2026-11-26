import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';

Map<String, int> _intMap(Object? v) => {
      for (final e in asMap(v).entries)
        if (intOrNull(e.value) != null) e.key: intOrNull(e.value)!,
    };

int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

class PublishAttempts extends Equatable {
  const PublishAttempts({
    this.total = 0,
    this.byChannel = const {},
    this.byResult = const {},
  });

  factory PublishAttempts.fromJson(Object? v) {
    final j = asMap(v);
    return PublishAttempts(
      total: intOr(j['total']),
      byChannel: _intMap(j['byChannel']),
      byResult: _intMap(j['byResult']),
    );
  }

  final int total;
  final Map<String, int> byChannel;
  final Map<String, int> byResult;

  Map<String, dynamic> toJson() =>
      {'total': total, 'byChannel': byChannel, 'byResult': byResult};

  @override
  List<Object?> get props => [total, byChannel, byResult];
}

/// Statistics of `GET /admin/stats` and `GET /admin/users/{userSub}/stats`
/// (Requirement 15.10).
class AdminStats extends Equatable {
  const AdminStats({
    required this.from,
    required this.to,
    this.casesCreated = 0,
    this.statusChanges = 0,
    this.sightingsReported = 0,
    this.posterGenerations = 0,
    this.reportGenerations = 0,
    this.posterByResult = const {},
    this.reportByResult = const {},
    this.publishAttempts = const PublishAttempts(),
    this.notifications = const {},
  });

  factory AdminStats.fromJson(Map<String, dynamic> json) {
    final poster = json['posterGenerations'];
    final report = json['reportGenerations'];
    final posterMap = poster is Map ? _intMap(asMap(poster)['byResult']) : const <String, int>{};
    final reportMap = report is Map ? _intMap(asMap(report)['byResult']) : const <String, int>{};
    final notif = asMap(json['notifications']);
    return AdminStats(
      from: str(json['from']),
      to: str(json['to']),
      casesCreated: intOr(json['casesCreated']),
      statusChanges: intOr(json['statusChanges']),
      sightingsReported: intOr(json['sightingsReported']),
      posterGenerations: poster is Map
          ? (intOrNull(poster['total']) ?? _sum(posterMap))
          : intOr(poster),
      reportGenerations: report is Map
          ? (intOrNull(report['total']) ?? _sum(reportMap))
          : intOr(report),
      posterByResult: posterMap,
      reportByResult: reportMap,
      publishAttempts: PublishAttempts.fromJson(json['publishAttempts']),
      notifications: {
        for (final e in notif.entries) e.key: _intMap(e.value),
      },
    );
  }

  /// `YYYY-MM-DD`.
  final String from;
  final String to;
  final int casesCreated;
  final int statusChanges;
  final int sightingsReported;
  final int posterGenerations;
  final int reportGenerations;
  final Map<String, int> posterByResult;
  final Map<String, int> reportByResult;
  final PublishAttempts publishAttempts;

  /// `{byChannel: {...}, byResult: {...}}`.
  final Map<String, Map<String, int>> notifications;

  Map<String, dynamic> toJson() => {
        'from': from,
        'to': to,
        'casesCreated': casesCreated,
        'statusChanges': statusChanges,
        'publishAttempts': publishAttempts.toJson(),
        'sightingsReported': sightingsReported,
        'notifications': notifications,
        'posterGenerations': {
          'total': posterGenerations,
          'byResult': posterByResult,
        },
        'reportGenerations': {
          'total': reportGenerations,
          'byResult': reportByResult,
        },
      };

  @override
  List<Object?> get props => [
        from,
        to,
        casesCreated,
        statusChanges,
        sightingsReported,
        posterGenerations,
        reportGenerations,
        posterByResult,
        reportByResult,
        publishAttempts,
        notifications,
      ];
}

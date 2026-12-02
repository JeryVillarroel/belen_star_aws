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

  Map<String, dynamic> toJson() => {
    'total': total,
    'byChannel': byChannel,
    'byResult': byResult,
  };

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
    final posterMap = poster is Map
        ? _intMap(asMap(poster)['byResult'])
        : const <String, int>{};
    final reportMap = report is Map
        ? _intMap(asMap(report)['byResult'])
        : const <String, int>{};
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
      notifications: {for (final e in notif.entries) e.key: _intMap(e.value)},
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

/// One row of `V_SYNC_STATUS` from `GET /admin/sync/status`
/// (Requirement 2.2).
class SyncStatusRow extends Equatable {
  const SyncStatusRow({
    required this.entity,
    this.lastSeq = 0,
    this.lastSyncAt,
    this.rowsApplied = 0,
    this.rowsErrored = 0,
    this.lastReconcileAt,
    this.lastReconcileSummary,
    this.pendingErrors = 0,
  });

  factory SyncStatusRow.fromJson(Map<String, dynamic> json) => SyncStatusRow(
    entity: str(json['entity']),
    lastSeq: intOr(json['lastSeq']),
    lastSyncAt: dateOrNull(json['lastSyncAt']),
    rowsApplied: intOr(json['rowsApplied']),
    rowsErrored: intOr(json['rowsErrored']),
    lastReconcileAt: dateOrNull(json['lastReconcileAt']),
    lastReconcileSummary: strOrNull(json['lastReconcileSummary']),
    pendingErrors: intOr(json['pendingErrors']),
  );

  final String entity;
  final int lastSeq;
  final DateTime? lastSyncAt;
  final int rowsApplied;
  final int rowsErrored;
  final DateTime? lastReconcileAt;
  final String? lastReconcileSummary;
  final int pendingErrors;

  @override
  List<Object?> get props => [
    entity,
    lastSeq,
    lastSyncAt,
    rowsApplied,
    rowsErrored,
    lastReconcileAt,
    lastReconcileSummary,
    pendingErrors,
  ];
}

/// One row of `V_CASE_SUMMARY` from `GET /admin/sync/cases`
/// (Requirement 3.1).
class SyncedCaseRow extends Equatable {
  const SyncedCaseRow({
    required this.caseId,
    this.status = '',
    this.personFullName = '',
    required this.createdAt,
    this.sightingsCount = 0,
    this.likelyMatchCount = 0,
    this.lastSightingAt,
  });

  factory SyncedCaseRow.fromJson(Map<String, dynamic> json) => SyncedCaseRow(
    caseId: str(json['caseId']),
    status: str(json['status']),
    personFullName: str(json['personFullName']),
    createdAt: dateOr(json['createdAt']),
    sightingsCount: intOr(json['sightingsCount']),
    likelyMatchCount: intOr(json['likelyMatchCount']),
    lastSightingAt: dateOrNull(json['lastSightingAt']),
  );

  final String caseId;
  final String status;
  final String personFullName;
  final DateTime createdAt;
  final int sightingsCount;
  final int likelyMatchCount;
  final DateTime? lastSightingAt;

  @override
  List<Object?> get props => [
    caseId,
    status,
    personFullName,
    createdAt,
    sightingsCount,
    likelyMatchCount,
    lastSightingAt,
  ];
}

/// One row of `SYNC_ERROR_LOG` from `GET /admin/sync/errors`
/// (Requirement 4.5).
class SyncErrorRow extends Equatable {
  const SyncErrorRow({
    required this.errorId,
    this.sourceTable = '',
    this.itemKey = '',
    this.errorCode = '',
    this.errorMessage = '',
    this.attempts = 0,
    required this.createdAt,
    this.state = '',
  });

  factory SyncErrorRow.fromJson(Map<String, dynamic> json) => SyncErrorRow(
    errorId: intOr(json['errorId']),
    sourceTable: str(json['sourceTable']),
    itemKey: str(json['itemKey']),
    errorCode: str(json['errorCode']),
    errorMessage: str(json['errorMessage']),
    attempts: intOr(json['attempts']),
    createdAt: dateOr(json['createdAt']),
    state: str(json['state']),
  );

  final int errorId;
  final String sourceTable;
  final String itemKey;
  final String errorCode;
  final String errorMessage;
  final int attempts;
  final DateTime createdAt;
  final String state;

  @override
  List<Object?> get props => [
    errorId,
    sourceTable,
    itemKey,
    errorCode,
    errorMessage,
    attempts,
    createdAt,
    state,
  ];
}

/// One page of `GET /admin/sync/cases` or `GET /admin/sync/errors`.
class SyncPage<T> extends Equatable {
  const SyncPage(this.items, this.nextToken, {this.queriedAt});

  /// Builds a page from a response body, mapping each item with [fromJson].
  factory SyncPage.fromJson(
    Object? body,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final j = asMap(body);
    return SyncPage<T>(
      [for (final m in mapList(j['items'])) fromJson(m)],
      strOrNull(j['nextToken']),
      queriedAt: dateOrNull(j['queriedAt']),
    );
  }

  final List<T> items;
  final String? nextToken;
  final DateTime? queriedAt;

  @override
  List<Object?> get props => [items, nextToken, queriedAt];
}

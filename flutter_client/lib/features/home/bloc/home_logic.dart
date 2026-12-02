import 'package:equatable/equatable.dart';

import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/models/case_models.dart';

/// Page size of each `GET /cases` call made by the Home.
const int homeCaseLimit = 20;

/// Page size of the public list used by a Denunciante in All cases.
const int homePublicCaseLimit = 50;

/// Statuses selected when the Home opens in staff mode.
const Set<String> homeDefaultStatuses = {'ACTIVO', 'EN_INVESTIGACION'};

/// Statuses of an open case.
const Set<String> homeOpenStatuses = {'ACTIVO', 'EN_INVESTIGACION'};

/// Canonical order of the four statuses.
const List<String> homeStatusOrder = [
  'ACTIVO',
  'EN_INVESTIGACION',
  'ENCONTRADO',
  'CERRADO',
];

/// View selected with the Scope_Switch.
enum HomeScope { defaultView, allCases }

/// True when the Home reads the public list instead of `GET /cases`.
bool usesPublicRoute(HomeMode mode, HomeScope scope) =>
    mode == HomeMode.complainant && scope == HomeScope.allCases;

/// Request plan of `GET /cases`: one entry per call, `null` meaning no
/// `status` filter, and an empty list meaning no request.
List<String?> statusesToRequest(
  HomeMode mode,
  Set<String> selected, {
  HomeScope scope = HomeScope.defaultView,
}) {
  switch (mode) {
    case HomeMode.none:
      return const [];
    case HomeMode.complainant:
      return scope == HomeScope.allCases ? const [] : const [null];
    case HomeMode.staff:
      if (scope == HomeScope.allCases) return List.of(homeStatusOrder);
      return [
        for (final s in homeStatusOrder)
          if (selected.contains(s)) s,
      ];
    case HomeMode.reporter:
      return scope == HomeScope.allCases
          ? List.of(homeStatusOrder)
          : ['ACTIVO', 'EN_INVESTIGACION'];
  }
}

/// Merges lists ordered by `createdAt` descending. The sort is stable.
List<CaseRecord> mergeNewestFirst(Iterable<List<CaseRecord>> lists) {
  final all = [for (final l in lists) ...l];
  final indexed = [for (var i = 0; i < all.length; i++) (i, all[i])];
  indexed.sort((a, b) {
    final c = b.$2.createdAt.compareTo(a.$2.createdAt);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Projects the merged cases for a mode, keeping their relative order.
List<CaseRecord> projectForMode(
  HomeMode mode,
  List<CaseRecord> cases, {
  required String viewerSub,
  required Set<String> selected,
  HomeScope scope = HomeScope.defaultView,
}) {
  switch (mode) {
    case HomeMode.none:
      return const [];
    case HomeMode.complainant:
      return [
        for (final c in cases)
          if (c.ownerSub == viewerSub) c,
      ];
    case HomeMode.staff:
      if (scope == HomeScope.allCases) return List.of(cases);
      return [
        for (final c in cases)
          if (selected.contains(c.status)) c,
      ];
    case HomeMode.reporter:
      if (scope == HomeScope.allCases) return List.of(cases);
      return [
        for (final c in cases)
          if (homeOpenStatuses.contains(c.status)) c,
      ];
  }
}

/// Keeps open public cases in server order as read-only card items.
List<HomeCardItem> projectPublicCases(List<PublicCase> cases) => [
  for (final c in cases)
    if (c.status != null && homeOpenStatuses.contains(c.status))
      HomeCardItem.fromPublic(c),
];

/// The likely-match indicator is shown only for a positive count.
bool showLikelyMatch(int? likelyMatchCount) => (likelyMatchCount ?? 0) > 0;

/// Common view model of a Home card.
class HomeCardItem extends Equatable {
  const HomeCardItem({
    required this.caseId,
    required this.fullName,
    this.status,
    this.photoUrl,
    this.likelyMatchCount,
    this.isPublicReadOnly = false,
    this.age,
    this.lastSeenAt,
    this.lastSeenAddress,
  });

  factory HomeCardItem.fromRecord(CaseRecord r) => HomeCardItem(
    caseId: r.caseId,
    fullName: r.data.fullName,
    status: r.status,
    photoUrl: r.media.mainPhotoUrl,
    likelyMatchCount: r.likelyMatchCount,
    age: r.data.age,
    lastSeenAt: r.data.lastSeenAt,
    lastSeenAddress: r.data.address.trim().isEmpty ? null : r.data.address,
  );

  /// Copies the identifier, name, status, photo URL and the public facts.
  factory HomeCardItem.fromPublic(PublicCase p) => HomeCardItem(
    caseId: p.caseId,
    fullName: p.fullName,
    status: p.status,
    photoUrl: p.photoUrl,
    isPublicReadOnly: true,
    age: p.age,
    lastSeenAt: p.lastSeenAt,
    lastSeenAddress: p.lastSeenAddress,
  );

  final String caseId;
  final String fullName;
  final String? status;
  final String? photoUrl;

  /// Null for public items.
  final int? likelyMatchCount;

  /// True: the tap opens the public detail and no owner action is shown.
  final bool isPublicReadOnly;

  /// Age, last-seen time and address shown under the photo (Req 20.8).
  final int? age;
  final DateTime? lastSeenAt;
  final String? lastSeenAddress;

  @override
  List<Object?> get props => [
    caseId,
    fullName,
    status,
    photoUrl,
    likelyMatchCount,
    isPublicReadOnly,
    age,
    lastSeenAt,
    lastSeenAddress,
  ];
}

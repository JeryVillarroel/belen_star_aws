import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/validation/date_range.dart';

/// One page of `GET /admin/users`.
class AdminUsersPage {
  const AdminUsersPage(this.items, this.nextToken);
  final List<AdminUser> items;
  final String? nextToken;
}

/// User administration and statistics calls (Req 15).
/// Every method throws a `Failure` on error. The `document` field is never
/// requested nor exposed (Req 15.11): [AdminUser] drops it on parse.
abstract class AdminRepository {
  /// [status] is `ENABLED` or `DISABLED`; null means no filter.
  Future<AdminUsersPage> listUsers({
    String? status,
    int limit = 50,
    String? nextToken,
  });

  /// Returns the user as updated by the server.
  Future<AdminUser> setUserStatus(String userSub, String status,
      {String? reason});

  /// Global statistics, or the statistics of [userSub] when given.
  Future<AdminStats> stats(DateRange range, {String? userSub});

  /// Oracle sync status per entity. Never paginated: [SyncPage.nextToken]
  /// is null. [SyncPage.queriedAt] carries the server query time.
  Future<SyncPage<SyncStatusRow>> syncStatus();

  /// Cases replicated in Oracle. [status] is an exact-match filter.
  Future<SyncPage<SyncedCaseRow>> syncCases({
    String? status,
    int limit = 25,
    String? nextToken,
  });

  /// Oracle sync errors. [state] is an exact-match filter.
  Future<SyncPage<SyncErrorRow>> syncErrors({
    String? state,
    int limit = 25,
    String? nextToken,
  });
}

class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository(this._api);

  final ApiClient _api;

  @override
  Future<AdminUsersPage> listUsers({
    String? status,
    int limit = 50,
    String? nextToken,
  }) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.adminUsers,
      query: {
        'status': ?status,
        'limit': '$limit',
        if (nextToken != null && nextToken.isNotEmpty) 'nextToken': nextToken,
      },
    );
    final body = asMap(res.data);
    final token = body['nextToken'];
    return AdminUsersPage(
      [for (final m in mapList(body['items'])) AdminUser.fromJson(m)],
      token is String && token.isNotEmpty ? token : null,
    );
  }

  @override
  Future<AdminUser> setUserStatus(String userSub, String status,
      {String? reason}) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.adminUserStatus,
      pathParams: {'userSub': userSub},
      data: {
        'status': status,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
    final body = asMap(res.data);
    final user = body['user'] is Map ? asMap(body['user']) : body;
    return AdminUser.fromJson({
      ...user,
      if (str(user['userSub']).isEmpty) 'userSub': userSub,
      if (str(user['status']).isEmpty) 'status': status,
    });
  }

  @override
  Future<AdminStats> stats(DateRange range, {String? userSub}) async {
    final query = {'from': range.fromParam, 'to': range.toParam};
    final res = userSub == null
        ? await _api.call<dynamic>(ApiRoutes.adminStats, query: query)
        : await _api.call<dynamic>(ApiRoutes.adminUserStats,
            pathParams: {'userSub': userSub}, query: query);
    return AdminStats.fromJson(asMap(res.data));
  }

  @override
  Future<SyncPage<SyncStatusRow>> syncStatus() async {
    final res = await _api.call<dynamic>(ApiRoutes.adminSyncStatus);
    return SyncPage.fromJson(res.data, SyncStatusRow.fromJson);
  }

  @override
  Future<SyncPage<SyncedCaseRow>> syncCases({
    String? status,
    int limit = 25,
    String? nextToken,
  }) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.adminSyncCases,
      query: {
        if (status != null && status.isNotEmpty) 'status': status,
        'limit': '$limit',
        if (nextToken != null && nextToken.isNotEmpty) 'nextToken': nextToken,
      },
    );
    return SyncPage.fromJson(res.data, SyncedCaseRow.fromJson);
  }

  @override
  Future<SyncPage<SyncErrorRow>> syncErrors({
    String? state,
    int limit = 25,
    String? nextToken,
  }) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.adminSyncErrors,
      query: {
        if (state != null && state.isNotEmpty) 'state': state,
        'limit': '$limit',
        if (nextToken != null && nextToken.isNotEmpty) 'nextToken': nextToken,
      },
    );
    return SyncPage.fromJson(res.data, SyncErrorRow.fromJson);
  }
}

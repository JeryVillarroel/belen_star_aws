import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/util/query_builders.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';

const int adminPageDefault = 50;
const int adminPageMin = 1;
const int adminPageMax = 100;
const int adminReasonMax = 500;
const String userEnabled = 'ENABLED';
const String userDisabled = 'DISABLED';
const List<String> adminUserStatusValues = [userEnabled, userDisabled];

sealed class AdminUsersEvent extends Equatable {
  const AdminUsersEvent();
  @override
  List<Object?> get props => const [];
}

class AdminUsersLoaded extends AdminUsersEvent {
  const AdminUsersLoaded();
}

/// Sends the `nextToken` returned by the previous page (Req 15.3).
class AdminUsersLoadMore extends AdminUsersEvent {
  const AdminUsersLoadMore(this.nextToken);
  final String nextToken;
  @override
  List<Object?> get props => [nextToken];
}

/// `null` status means no filter.
class AdminUsersStatusFilterChanged extends AdminUsersEvent {
  const AdminUsersStatusFilterChanged(this.status);
  final String? status;
  @override
  List<Object?> get props => [status];
}

class AdminUsersLimitChanged extends AdminUsersEvent {
  const AdminUsersLimitChanged(this.limit);
  final int limit;
  @override
  List<Object?> get props => [limit];
}

/// Sets [userSub] to [newStatus] with an optional [reason] (Req 15.4).
class AdminUsersStatusToggled extends AdminUsersEvent {
  const AdminUsersStatusToggled(this.userSub, this.newStatus, {this.reason = ''});
  final String userSub;
  final String newStatus;
  final String reason;
  @override
  List<Object?> get props => [userSub, newStatus, reason];
}

enum AdminUsersStatus { loading, loaded, failure }

class AdminUsersState extends Equatable {
  const AdminUsersState({
    this.status = AdminUsersStatus.loading,
    this.users = const PagedList<AdminUser>(),
    this.statusFilter,
    this.limit = adminPageDefault,
    this.loadingMore = false,
    this.busySub,
    this.failure,
    this.actionFailure,
    this.actionSeq = 0,
  });

  final AdminUsersStatus status;
  final PagedList<AdminUser> users;
  final String? statusFilter;
  final int limit;
  final bool loadingMore;

  /// User whose status change is in flight.
  final String? busySub;

  /// Failure of the list load.
  final Failure? failure;

  /// Failure of the last load-more or status change. The displayed list is
  /// unchanged when this is set (Req 15.5, 15.6).
  final Failure? actionFailure;

  /// Incremented on every status change result so the UI can react once.
  final int actionSeq;

  AdminUsersState copyWith({
    AdminUsersStatus? status,
    PagedList<AdminUser>? users,
    String? Function()? statusFilter,
    int? limit,
    bool? loadingMore,
    String? Function()? busySub,
    Failure? Function()? failure,
    Failure? Function()? actionFailure,
    int? actionSeq,
  }) =>
      AdminUsersState(
        status: status ?? this.status,
        users: users ?? this.users,
        statusFilter: statusFilter != null ? statusFilter() : this.statusFilter,
        limit: limit ?? this.limit,
        loadingMore: loadingMore ?? this.loadingMore,
        busySub: busySub != null ? busySub() : this.busySub,
        failure: failure != null ? failure() : this.failure,
        actionFailure:
            actionFailure != null ? actionFailure() : this.actionFailure,
        actionSeq: actionSeq ?? this.actionSeq,
      );

  @override
  List<Object?> get props => [
        status,
        users.items,
        users.nextToken,
        statusFilter,
        limit,
        loadingMore,
        busySub,
        failure,
        actionFailure,
        actionSeq,
      ];
}

/// User list with filter, load more, and enable/disable (Req 15.2 to 15.6).
class AdminUsersBloc extends Bloc<AdminUsersEvent, AdminUsersState> {
  AdminUsersBloc(this._repo) : super(const AdminUsersState()) {
    on<AdminUsersLoaded>((e, emit) => _load(emit));
    on<AdminUsersStatusFilterChanged>((e, emit) {
      final next = adminUserStatusValues.contains(e.status) ? e.status : null;
      return _load(emit, status: () => next);
    });
    on<AdminUsersLimitChanged>((e, emit) => _load(emit,
        limit: clampLimit(e.limit, adminPageMin, adminPageMax)));
    on<AdminUsersLoadMore>(_loadMore);
    on<AdminUsersStatusToggled>(_toggle);
  }

  final AdminRepository _repo;

  Future<void> _load(
    Emitter<AdminUsersState> emit, {
    String? Function()? status,
    int? limit,
  }) async {
    final next = state.copyWith(
      status: AdminUsersStatus.loading,
      statusFilter: status,
      limit: limit,
      users: const PagedList<AdminUser>(),
      loadingMore: false,
      failure: () => null,
      actionFailure: () => null,
    );
    emit(next);
    try {
      final page = await _repo.listUsers(
          status: next.statusFilter, limit: next.limit);
      emit(next.copyWith(
        status: AdminUsersStatus.loaded,
        users: const PagedList<AdminUser>().append(page.items, page.nextToken),
      ));
    } on Failure catch (f) {
      emit(next.copyWith(status: AdminUsersStatus.failure, failure: () => f));
    }
  }

  Future<void> _loadMore(
      AdminUsersLoadMore e, Emitter<AdminUsersState> emit) async {
    if (state.loadingMore || state.status != AdminUsersStatus.loaded) return;
    emit(state.copyWith(loadingMore: true, actionFailure: () => null));
    try {
      final page = await _repo.listUsers(
        status: state.statusFilter,
        limit: state.limit,
        nextToken: e.nextToken,
      );
      emit(state.copyWith(
        loadingMore: false,
        users: state.users.append(page.items, page.nextToken),
      ));
    } on Failure catch (f) {
      emit(state.copyWith(
        loadingMore: false,
        actionFailure: () => f,
        actionSeq: state.actionSeq + 1,
      ));
    }
  }

  Future<void> _toggle(
      AdminUsersStatusToggled e, Emitter<AdminUsersState> emit) async {
    if (state.busySub != null) return;
    if (!adminUserStatusValues.contains(e.newStatus)) return;
    final reason = e.reason.trim();
    if (charLength(reason) > adminReasonMax) return;
    emit(state.copyWith(busySub: () => e.userSub, actionFailure: () => null));
    try {
      final updated = await _repo.setUserStatus(e.userSub, e.newStatus,
          reason: reason.isEmpty ? null : reason);
      final items = [
        for (final u in state.users.items)
          if (u.userSub == e.userSub) u.copyWith(status: updated.status) else u,
      ];
      emit(state.copyWith(
        busySub: () => null,
        users: PagedList<AdminUser>(
            items: items, nextToken: state.users.nextToken),
        actionSeq: state.actionSeq + 1,
      ));
    } on Failure catch (f) {
      // The displayed status stays as it was (Req 15.5, 15.6).
      emit(state.copyWith(
        busySub: () => null,
        actionFailure: () => f,
        actionSeq: state.actionSeq + 1,
      ));
    }
  }
}

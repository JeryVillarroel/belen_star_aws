import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';

const int syncPageDefault = 25;
const String syncStatePending = 'PENDIENTE';
const String syncStateReprocessed = 'REPROCESADO';
const String syncStateDiscarded = 'DESCARTADO';
const List<String> syncErrorStateValues = [
  syncStatePending,
  syncStateReprocessed,
  syncStateDiscarded,
];

sealed class SyncMonitorEvent extends Equatable {
  const SyncMonitorEvent();
  @override
  List<Object?> get props => const [];
}

class SyncStatusLoaded extends SyncMonitorEvent {
  const SyncStatusLoaded();
}

class SyncCasesLoaded extends SyncMonitorEvent {
  const SyncCasesLoaded();
}

/// `null` status means no filter.
class SyncCasesFilterChanged extends SyncMonitorEvent {
  const SyncCasesFilterChanged(this.status);
  final String? status;
  @override
  List<Object?> get props => [status];
}

/// Loads the next cases page using the token held in the state.
class SyncCasesLoadMore extends SyncMonitorEvent {
  const SyncCasesLoadMore();
}

class SyncErrorsLoaded extends SyncMonitorEvent {
  const SyncErrorsLoaded();
}

/// `null` state means no filter.
class SyncErrorsFilterChanged extends SyncMonitorEvent {
  const SyncErrorsFilterChanged(this.state);
  final String? state;
  @override
  List<Object?> get props => [state];
}

/// Loads the next errors page using the token held in the state.
class SyncErrorsLoadMore extends SyncMonitorEvent {
  const SyncErrorsLoadMore();
}

enum SyncSectionStatus { loading, loaded, failure }

/// State of one independent table (status, cases or errors).
class SyncSection<T> extends Equatable {
  const SyncSection({
    this.status = SyncSectionStatus.loading,
    this.rows = const PagedList(),
    this.filter,
    this.loadingMore = false,
    this.queriedAt,
    this.failure,
    this.actionFailure,
    this.actionSeq = 0,
  });

  final SyncSectionStatus status;
  final PagedList<T> rows;

  /// Exact-match filter (case status or error state); null means none.
  final String? filter;
  final bool loadingMore;

  /// Server query time of the latest successful response.
  final DateTime? queriedAt;

  /// Failure of the section load.
  final Failure? failure;

  /// Failure of the last load-more. The displayed rows are unchanged.
  final Failure? actionFailure;
  final int actionSeq;

  SyncSection<T> copyWith({
    SyncSectionStatus? status,
    PagedList<T>? rows,
    String? Function()? filter,
    bool? loadingMore,
    DateTime? Function()? queriedAt,
    Failure? Function()? failure,
    Failure? Function()? actionFailure,
    int? actionSeq,
  }) =>
      SyncSection<T>(
        status: status ?? this.status,
        rows: rows ?? this.rows,
        filter: filter != null ? filter() : this.filter,
        loadingMore: loadingMore ?? this.loadingMore,
        queriedAt: queriedAt != null ? queriedAt() : this.queriedAt,
        failure: failure != null ? failure() : this.failure,
        actionFailure:
            actionFailure != null ? actionFailure() : this.actionFailure,
        actionSeq: actionSeq ?? this.actionSeq,
      );

  @override
  List<Object?> get props => [
        status,
        rows.items,
        rows.nextToken,
        filter,
        loadingMore,
        queriedAt,
        failure,
        actionFailure,
        actionSeq,
      ];
}

class SyncMonitorState extends Equatable {
  const SyncMonitorState({
    this.status = const SyncSection<SyncStatusRow>(),
    this.cases = const SyncSection<SyncedCaseRow>(),
    this.errors = const SyncSection<SyncErrorRow>(),
  });

  final SyncSection<SyncStatusRow> status;
  final SyncSection<SyncedCaseRow> cases;
  final SyncSection<SyncErrorRow> errors;

  SyncMonitorState copyWith({
    SyncSection<SyncStatusRow>? status,
    SyncSection<SyncedCaseRow>? cases,
    SyncSection<SyncErrorRow>? errors,
  }) =>
      SyncMonitorState(
        status: status ?? this.status,
        cases: cases ?? this.cases,
        errors: errors ?? this.errors,
      );

  @override
  List<Object?> get props => [status, cases, errors];
}

/// Oracle sync monitor: three independent sections. A load, filter change,
/// page or failure in one section never changes the other two (Req 5.3, 5.4).
/// Each emit is built from the current state after every await so concurrent
/// sections do not overwrite each other.
class SyncMonitorBloc extends Bloc<SyncMonitorEvent, SyncMonitorState> {
  SyncMonitorBloc(this._repo) : super(const SyncMonitorState()) {
    on<SyncStatusLoaded>((e, emit) => _loadStatus(emit));
    on<SyncCasesLoaded>((e, emit) => _loadCases(emit));
    on<SyncCasesFilterChanged>((e, emit) {
      final f = e.status == null || e.status!.isEmpty ? null : e.status;
      return _loadCases(emit, filter: () => f);
    });
    on<SyncCasesLoadMore>((e, emit) => _moreCases(emit));
    on<SyncErrorsLoaded>((e, emit) => _loadErrors(emit));
    on<SyncErrorsFilterChanged>((e, emit) {
      final f = syncErrorStateValues.contains(e.state) ? e.state : null;
      return _loadErrors(emit, filter: () => f);
    });
    on<SyncErrorsLoadMore>((e, emit) => _moreErrors(emit));
  }

  final AdminRepository _repo;

  Future<void> _loadStatus(Emitter<SyncMonitorState> emit) async {
    emit(state.copyWith(
      status: state.status.copyWith(
        status: SyncSectionStatus.loading,
        rows: const PagedList<SyncStatusRow>(),
        failure: () => null,
      ),
    ));
    try {
      final page = await _repo.syncStatus();
      emit(state.copyWith(
        status: state.status.copyWith(
          status: SyncSectionStatus.loaded,
          rows: const PagedList<SyncStatusRow>().append(page.items, null),
          queriedAt: () => page.queriedAt,
        ),
      ));
    } on Failure catch (f) {
      emit(state.copyWith(
        status: state.status
            .copyWith(status: SyncSectionStatus.failure, failure: () => f),
      ));
    }
  }

  Future<void> _loadCases(
    Emitter<SyncMonitorState> emit, {
    String? Function()? filter,
  }) async {
    emit(state.copyWith(
      cases: state.cases.copyWith(
        status: SyncSectionStatus.loading,
        filter: filter,
        rows: const PagedList<SyncedCaseRow>(),
        loadingMore: false,
        failure: () => null,
        actionFailure: () => null,
      ),
    ));
    final requested = state.cases.filter;
    try {
      final page =
          await _repo.syncCases(status: requested, limit: syncPageDefault);
      if (state.cases.filter != requested) return; // superseded
      emit(state.copyWith(
        cases: state.cases.copyWith(
          status: SyncSectionStatus.loaded,
          rows: const PagedList<SyncedCaseRow>()
              .append(page.items, page.nextToken),
          queriedAt: () => page.queriedAt,
        ),
      ));
    } on Failure catch (f) {
      if (state.cases.filter != requested) return;
      emit(state.copyWith(
        cases: state.cases
            .copyWith(status: SyncSectionStatus.failure, failure: () => f),
      ));
    }
  }

  Future<void> _moreCases(Emitter<SyncMonitorState> emit) async {
    final token = state.cases.rows.nextToken;
    if (state.cases.loadingMore ||
        state.cases.status != SyncSectionStatus.loaded ||
        token == null) {
      return;
    }
    final requested = state.cases.filter;
    emit(state.copyWith(
      cases:
          state.cases.copyWith(loadingMore: true, actionFailure: () => null),
    ));
    try {
      final page = await _repo.syncCases(
          status: requested, limit: syncPageDefault, nextToken: token);
      if (state.cases.filter != requested) return;
      emit(state.copyWith(
        cases: state.cases.copyWith(
          loadingMore: false,
          rows: state.cases.rows.append(page.items, page.nextToken),
          queriedAt: () => page.queriedAt,
        ),
      ));
    } on Failure catch (f) {
      if (state.cases.filter != requested) return;
      emit(state.copyWith(
        cases: state.cases.copyWith(
          loadingMore: false,
          actionFailure: () => f,
          actionSeq: state.cases.actionSeq + 1,
        ),
      ));
    }
  }

  Future<void> _loadErrors(
    Emitter<SyncMonitorState> emit, {
    String? Function()? filter,
  }) async {
    emit(state.copyWith(
      errors: state.errors.copyWith(
        status: SyncSectionStatus.loading,
        filter: filter,
        rows: const PagedList<SyncErrorRow>(),
        loadingMore: false,
        failure: () => null,
        actionFailure: () => null,
      ),
    ));
    final requested = state.errors.filter;
    try {
      final page =
          await _repo.syncErrors(state: requested, limit: syncPageDefault);
      if (state.errors.filter != requested) return;
      emit(state.copyWith(
        errors: state.errors.copyWith(
          status: SyncSectionStatus.loaded,
          rows: const PagedList<SyncErrorRow>()
              .append(page.items, page.nextToken),
          queriedAt: () => page.queriedAt,
        ),
      ));
    } on Failure catch (f) {
      if (state.errors.filter != requested) return;
      emit(state.copyWith(
        errors: state.errors
            .copyWith(status: SyncSectionStatus.failure, failure: () => f),
      ));
    }
  }

  Future<void> _moreErrors(Emitter<SyncMonitorState> emit) async {
    final token = state.errors.rows.nextToken;
    if (state.errors.loadingMore ||
        state.errors.status != SyncSectionStatus.loaded ||
        token == null) {
      return;
    }
    final requested = state.errors.filter;
    emit(state.copyWith(
      errors:
          state.errors.copyWith(loadingMore: true, actionFailure: () => null),
    ));
    try {
      final page = await _repo.syncErrors(
          state: requested, limit: syncPageDefault, nextToken: token);
      if (state.errors.filter != requested) return;
      emit(state.copyWith(
        errors: state.errors.copyWith(
          loadingMore: false,
          rows: state.errors.rows.append(page.items, page.nextToken),
          queriedAt: () => page.queriedAt,
        ),
      ));
    } on Failure catch (f) {
      if (state.errors.filter != requested) return;
      emit(state.copyWith(
        errors: state.errors.copyWith(
          loadingMore: false,
          actionFailure: () => f,
          actionSeq: state.errors.actionSeq + 1,
        ),
      ));
    }
  }
}

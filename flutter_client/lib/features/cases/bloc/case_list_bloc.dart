import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/util/query_builders.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';

const int caseListPageDefault = 50;

sealed class CaseListEvent extends Equatable {
  const CaseListEvent();
  @override
  List<Object?> get props => const [];
}

class CaseListOpened extends CaseListEvent {
  const CaseListOpened();
}

/// `null` status means no filter.
class CaseListFilterChanged extends CaseListEvent {
  const CaseListFilterChanged(this.status);
  final String? status;
  @override
  List<Object?> get props => [status];
}

class CaseListLimitChanged extends CaseListEvent {
  const CaseListLimitChanged(this.limit);
  final int limit;
  @override
  List<Object?> get props => [limit];
}

class CaseListRefreshed extends CaseListEvent {
  const CaseListRefreshed();
}

enum CaseListStatus { loading, loaded, failure }

class CaseListState extends Equatable {
  const CaseListState({
    this.status = CaseListStatus.loading,
    this.cases = const [],
    this.statusFilter,
    this.limit = caseListPageDefault,
    this.failure,
  });

  final CaseListStatus status;
  final List<CaseRecord> cases;
  final String? statusFilter;
  final int limit;
  final Failure? failure;

  CaseListState copyWith({
    CaseListStatus? status,
    List<CaseRecord>? cases,
    String? Function()? statusFilter,
    int? limit,
    Failure? Function()? failure,
  }) =>
      CaseListState(
        status: status ?? this.status,
        cases: cases ?? this.cases,
        statusFilter: statusFilter != null ? statusFilter() : this.statusFilter,
        limit: limit ?? this.limit,
        failure: failure != null ? failure() : this.failure,
      );

  @override
  List<Object?> get props => [status, cases, statusFilter, limit, failure];
}

/// Case list with status and page-size filters (Req 9.1 to 9.3).
/// The order returned by the API (newest first) is kept as is.
class CaseListBloc extends Bloc<CaseListEvent, CaseListState> {
  CaseListBloc(this._repo) : super(const CaseListState()) {
    on<CaseListOpened>((e, emit) => _load(emit));
    on<CaseListRefreshed>((e, emit) => _load(emit));
    on<CaseListFilterChanged>((e, emit) {
      final next = e.status != null && caseStatusValues.contains(e.status)
          ? e.status
          : null;
      return _load(emit, status: () => next);
    });
    on<CaseListLimitChanged>((e, emit) => _load(emit,
        limit: clampLimit(e.limit, caseListMinLimit, caseListMaxLimit)));
  }

  final CasesRepository _repo;

  Future<void> _load(
    Emitter<CaseListState> emit, {
    String? Function()? status,
    int? limit,
  }) async {
    final next = state.copyWith(
      status: CaseListStatus.loading,
      statusFilter: status,
      limit: limit,
      failure: () => null,
    );
    emit(next);
    try {
      final cases =
          await _repo.list(status: next.statusFilter, limit: next.limit);
      emit(next.copyWith(status: CaseListStatus.loaded, cases: cases));
    } on Failure catch (f) {
      emit(next.copyWith(
          status: CaseListStatus.failure, cases: const [], failure: () => f));
    }
  }
}

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/ordering.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';

sealed class CaseDetailEvent extends Equatable {
  const CaseDetailEvent();
  @override
  List<Object?> get props => const [];
}

class CaseDetailOpened extends CaseDetailEvent {
  const CaseDetailOpened(this.caseId);
  final String caseId;
  @override
  List<Object?> get props => [caseId];
}

class CaseHistoryOpened extends CaseDetailEvent {
  const CaseHistoryOpened();
}

class CaseStatusChanged extends CaseDetailEvent {
  const CaseStatusChanged(this.status, this.note);
  final String status;
  final String note;
  @override
  List<Object?> get props => [status, note];
}

class CaseEditSubmitted extends CaseDetailEvent {
  const CaseEditSubmitted(this.data);
  final CaseData data;
  @override
  List<Object?> get props => [data];
}

enum CaseDetailStatus { loading, loaded, notAvailable, failure }

/// One-shot outcome of the last action, shown as a message by the UI.
enum CaseDetailNotice { none, statusUpdated, statusConflict, edited, editConflict }

class CaseDetailState extends Equatable {
  const CaseDetailState({
    this.status = CaseDetailStatus.loading,
    this.record,
    this.capabilities,
    this.history = const [],
    this.historyLoading = false,
    this.busy = false,
    this.editHidden = false,
    this.notice = CaseDetailNotice.none,
    this.noticeId = 0,
    this.failure,
    this.validation,
  });

  final CaseDetailStatus status;
  final CaseRecord? record;
  final CaseCapabilities? capabilities;

  /// Ascending by timestamp (Req 9.5).
  final List<HistoryEntry> history;
  final bool historyLoading;
  final bool busy;

  /// Set after a 409 on edit: the edit action is hidden (Req 11.4).
  final bool editHidden;
  final CaseDetailNotice notice;
  final int noticeId;
  final Failure? failure;
  final Map<String, String>? validation;

  bool get canEdit => !editHidden && (capabilities?.canEdit ?? false);

  CaseDetailState copyWith({
    CaseDetailStatus? status,
    CaseRecord? record,
    CaseCapabilities? capabilities,
    List<HistoryEntry>? history,
    bool? historyLoading,
    bool? busy,
    bool? editHidden,
    CaseDetailNotice? notice,
    Failure? Function()? failure,
    Map<String, String>? Function()? validation,
  }) =>
      CaseDetailState(
        status: status ?? this.status,
        record: record ?? this.record,
        capabilities: capabilities ?? this.capabilities,
        history: history ?? this.history,
        historyLoading: historyLoading ?? this.historyLoading,
        busy: busy ?? this.busy,
        editHidden: editHidden ?? this.editHidden,
        notice: notice ?? this.notice,
        noticeId: notice != null ? noticeId + 1 : noticeId,
        failure: failure != null ? failure() : this.failure,
        validation: validation != null ? validation() : this.validation,
      );

  @override
  List<Object?> get props => [
        status,
        record,
        capabilities,
        history,
        historyLoading,
        busy,
        editHidden,
        notice,
        noticeId,
        failure,
        validation,
      ];
}

/// Case detail, history, edit, and status change (Req 9.4 to 9.9, 11).
class CaseDetailBloc extends Bloc<CaseDetailEvent, CaseDetailState> {
  CaseDetailBloc(this._repo, this._viewer) : super(const CaseDetailState()) {
    on<CaseDetailOpened>(_onOpened);
    on<CaseHistoryOpened>(_onHistory);
    on<CaseStatusChanged>(_onStatus);
    on<CaseEditSubmitted>(_onEdit);
  }

  final CasesRepository _repo;
  final Viewer _viewer;
  String _caseId = '';

  /// Id of the case being shown (empty before the first open).
  String get caseId => _caseId;

  CaseCapabilities _caps(CaseRecord r) => CaseCapabilities.derive(_viewer,
      ownerSub: r.ownerSub, status: r.status);

  /// 403 and 404 both mean "not available" (Req 9.7).
  static bool _isNotAvailable(Failure f) =>
      f is NotAvailableFailure || f is ForbiddenFailure;

  Future<void> _onOpened(
      CaseDetailOpened e, Emitter<CaseDetailState> emit) async {
    _caseId = e.caseId;
    emit(const CaseDetailState());
    try {
      final r = await _repo.get(e.caseId);
      emit(CaseDetailState(
          status: CaseDetailStatus.loaded, record: r, capabilities: _caps(r)));
    } on Failure catch (f) {
      emit(CaseDetailState(
        status: _isNotAvailable(f)
            ? CaseDetailStatus.notAvailable
            : CaseDetailStatus.failure,
        failure: f,
      ));
    }
  }

  Future<void> _onHistory(
      CaseHistoryOpened e, Emitter<CaseDetailState> emit) async {
    emit(state.copyWith(historyLoading: true, failure: () => null));
    try {
      final h = await _repo.history(_caseId);
      emit(state.copyWith(
          history: sortHistoryAscending(h), historyLoading: false));
    } on Failure catch (f) {
      if (_isNotAvailable(f)) {
        emit(state.copyWith(
            status: CaseDetailStatus.notAvailable,
            historyLoading: false,
            failure: () => f));
      } else {
        emit(state.copyWith(historyLoading: false, failure: () => f));
      }
    }
  }

  Future<void> _onStatus(
      CaseStatusChanged e, Emitter<CaseDetailState> emit) async {
    final current = state.record;
    if (current == null || state.busy) return;
    if (!(state.capabilities?.canChangeStatus ?? false)) return;
    // Same guard as the UI (Req 11.7, 11.8): no API call otherwise.
    if (!canSubmitStatusChange(
        currentStatus: current.status,
        selectedStatus: e.status,
        note: e.note)) {
      return;
    }
    emit(state.copyWith(busy: true, failure: () => null));
    try {
      await _repo.changeStatus(_caseId, e.status, e.note);
      await _refresh(emit, CaseDetailNotice.statusUpdated);
    } on ConflictFailure {
      await _refresh(emit, CaseDetailNotice.statusConflict);
    } on Failure catch (f) {
      emit(state.copyWith(busy: false, failure: () => f));
    }
  }

  Future<void> _onEdit(
      CaseEditSubmitted e, Emitter<CaseDetailState> emit) async {
    if (state.record == null || state.busy || !state.canEdit) return;
    emit(state.copyWith(
        busy: true, failure: () => null, validation: () => null));
    try {
      await _repo.update(_caseId, e.data);
      await _refresh(emit, CaseDetailNotice.edited);
    } on ConflictFailure {
      // Found or closed case: show the message and hide the edit action.
      emit(state.copyWith(
          busy: false,
          editHidden: true,
          notice: CaseDetailNotice.editConflict));
    } on ValidationFailure catch (f) {
      emit(state.copyWith(
          busy: false, failure: () => f, validation: () => f.fieldErrors));
    } on Failure catch (f) {
      emit(state.copyWith(busy: false, failure: () => f));
    }
  }

  /// Reloads the case and its history after a write (Req 11.6).
  Future<void> _refresh(
      Emitter<CaseDetailState> emit, CaseDetailNotice notice) async {
    try {
      final r = await _repo.get(_caseId);
      final h = await _repo.history(_caseId);
      emit(state.copyWith(
        status: CaseDetailStatus.loaded,
        record: r,
        capabilities: _caps(r),
        history: sortHistoryAscending(h),
        busy: false,
        notice: notice,
        failure: () => null,
      ));
    } on Failure catch (f) {
      emit(state.copyWith(busy: false, notice: notice, failure: () => f));
    }
  }
}

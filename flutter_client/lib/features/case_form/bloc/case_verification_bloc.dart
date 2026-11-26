import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/util/countdown_carousel.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';

// Events ---------------------------------------------------------------------

sealed class CaseVerificationEvent extends Equatable {
  const CaseVerificationEvent();
  @override
  List<Object?> get props => const [];
}

/// Requests a new code (Req 10.3).
class CaseCodeRequested extends CaseVerificationEvent {
  const CaseCodeRequested();
}

/// Submits the typed code (Req 10.4).
class CaseCodeSubmitted extends CaseVerificationEvent {
  const CaseCodeSubmitted(this.code);
  final String code;
  @override
  List<Object?> get props => [code];
}

/// Clears the confirmed token and the issued code (after a token rejection or
/// expiry) so the user starts at the code request step again.
class CaseVerificationReset extends CaseVerificationEvent {
  const CaseVerificationReset();
}

class CaseVerificationTick extends CaseVerificationEvent {
  const CaseVerificationTick();
}

// State ----------------------------------------------------------------------

enum CaseVerificationStatus { idle, requesting, verifying, confirmed }

class CaseVerificationState extends Equatable {
  const CaseVerificationState({
    this.status = CaseVerificationStatus.idle,
    this.expiresAt,
    this.resendAvailableAt,
    this.now,
    this.remainingAttempts,
    this.failure,
    this.codeInvalid = false,
    this.token,
  });

  final CaseVerificationStatus status;
  final DateTime? expiresAt;
  final DateTime? resendAvailableAt;
  final DateTime? now;
  final int? remainingAttempts;
  final Failure? failure;

  /// The submitted code was not exactly 6 digits: no API call (Req 10.5).
  final bool codeInvalid;

  /// Confirmed Case_Token. In memory only (Req 10.4, 10.16).
  final CaseToken? token;

  bool get busy =>
      status == CaseVerificationStatus.requesting ||
      status == CaseVerificationStatus.verifying;

  bool get codeIssued => expiresAt != null;

  int? get expiresInSeconds => (expiresAt == null || now == null)
      ? null
      : resendRemainingSeconds(now!, expiresAt!);

  int get resendInSeconds => (resendAvailableAt == null || now == null)
      ? 0
      : resendRemainingSeconds(now!, resendAvailableAt!);

  bool get canRequestCode => !busy && resendInSeconds == 0;

  @override
  List<Object?> get props => [
        status,
        expiresAt,
        resendAvailableAt,
        now,
        remainingAttempts,
        failure,
        codeInvalid,
        token,
      ];
}

// Bloc -----------------------------------------------------------------------

class CaseVerificationBloc
    extends Bloc<CaseVerificationEvent, CaseVerificationState> {
  CaseVerificationBloc({
    required CaseRegistrationRepository repository,
    DateTime Function()? clock,
    this.tickInterval = const Duration(seconds: 1),
  })  : _repo = repository,
        _clock = clock ?? DateTime.now,
        super(const CaseVerificationState()) {
    on<CaseCodeRequested>(_onRequested);
    on<CaseCodeSubmitted>(_onSubmitted);
    on<CaseVerificationReset>(_onReset);
    on<CaseVerificationTick>(_onTick);
  }

  final CaseRegistrationRepository _repo;
  final DateTime Function() _clock;
  final Duration tickInterval;
  Timer? _timer;

  Future<void> _onRequested(
      CaseCodeRequested e, Emitter<CaseVerificationState> emit) async {
    final now = _clock().toUtc();
    if (state.busy || !canResend(now, state.resendAvailableAt ?? now)) return;
    emit(_copy(status: CaseVerificationStatus.requesting, now: now));
    try {
      final issue = await _repo.requestCode();
      emit(CaseVerificationState(
        expiresAt: issue.expiresAt,
        resendAvailableAt: issue.resendAvailableAt,
        now: _clock().toUtc(),
      ));
      _startTimer();
    } on RateLimitedFailure catch (f) {
      final n = _clock().toUtc();
      final wait = f.retryAfterSeconds;
      emit(_copy(
        status: CaseVerificationStatus.idle,
        now: n,
        failure: f,
        resendAvailableAt: wait == null ? null : n.add(Duration(seconds: wait)),
      ));
      if (wait != null) _startTimer();
    } on Failure catch (f) {
      emit(_copy(status: CaseVerificationStatus.idle, failure: f));
    }
  }

  Future<void> _onSubmitted(
      CaseCodeSubmitted e, Emitter<CaseVerificationState> emit) async {
    if (state.busy) return;
    final code = e.code.trim();
    if (!isValidVerificationCode(code)) {
      emit(_copy(
          status: CaseVerificationStatus.idle,
          codeInvalid: true,
          clearFailure: true));
      return;
    }
    emit(_copy(status: CaseVerificationStatus.verifying, clearFailure: true));
    try {
      final token = await _repo.confirmCode(code);
      _timer?.cancel();
      emit(CaseVerificationState(
        status: CaseVerificationStatus.confirmed,
        now: _clock().toUtc(),
        token: token,
      ));
    } on CodeIncorrectFailure catch (f) {
      emit(_copy(
        status: CaseVerificationStatus.idle,
        failure: f,
        remainingAttempts: f.remainingAttempts,
      ));
    } on Failure catch (f) {
      emit(_copy(status: CaseVerificationStatus.idle, failure: f));
    }
  }

  void _onReset(CaseVerificationReset e, Emitter<CaseVerificationState> emit) {
    _timer?.cancel();
    emit(CaseVerificationState(now: _clock().toUtc()));
  }

  void _onTick(CaseVerificationTick e, Emitter<CaseVerificationState> emit) {
    final now = _clock().toUtc();
    emit(_copy(now: now));
    final pending = (state.expiresAt != null && state.expiresAt!.isAfter(now)) ||
        (state.resendAvailableAt != null &&
            state.resendAvailableAt!.isAfter(now));
    if (!pending) _timer?.cancel();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(tickInterval, (_) {
      if (!isClosed) add(const CaseVerificationTick());
    });
  }

  CaseVerificationState _copy({
    CaseVerificationStatus? status,
    DateTime? now,
    DateTime? resendAvailableAt,
    int? remainingAttempts,
    Failure? failure,
    bool clearFailure = false,
    bool codeInvalid = false,
  }) =>
      CaseVerificationState(
        status: status ?? state.status,
        expiresAt: state.expiresAt,
        resendAvailableAt: resendAvailableAt ?? state.resendAvailableAt,
        now: now ?? state.now,
        remainingAttempts: clearFailure
            ? null
            : (remainingAttempts ?? state.remainingAttempts),
        failure: clearFailure ? null : (failure ?? state.failure),
        codeInvalid: codeInvalid,
        token: state.token,
      );

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

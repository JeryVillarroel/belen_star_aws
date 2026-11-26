import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/util/countdown_carousel.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class OnboardingEvent extends Equatable {
  const OnboardingEvent();
  @override
  List<Object?> get props => const [];
}

/// Loads `GET /users/me` (on session start and to refresh, Req 6.1, 6.12).
class ProfileRequested extends OnboardingEvent {
  const ProfileRequested();
}

/// Requests a new verification code (Req 6.3).
class CodeRequested extends OnboardingEvent {
  const CodeRequested();
}

/// Submits the typed code (Req 6.5, 6.6).
class CodeSubmitted extends OnboardingEvent {
  const CodeSubmitted(this.code);
  final String code;
  @override
  List<Object?> get props => [code];
}

/// One-second clock tick that refreshes the countdowns.
class Tick extends OnboardingEvent {
  const Tick();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

enum OnboardingStatus {
  idle,
  loadingProfile,
  requestingCode,
  verifying,

  /// Verification succeeded: show the success animation, then go home (Req 6.13).
  verified,

  /// The API said ALREADY_VERIFIED and the profile was refreshed: go home (Req 6.12).
  alreadyVerified,
}

class OnboardingState extends Equatable {
  const OnboardingState({
    this.status = OnboardingStatus.idle,
    this.profile,
    this.expiresAt,
    this.resendAvailableAt,
    this.now,
    this.remainingAttempts,
    this.failure,
    this.codeInvalid = false,
  });

  final OnboardingStatus status;

  /// `GET /users/me` result, kept for the whole session (Req 6.1).
  final UserProfile? profile;
  final DateTime? expiresAt;
  final DateTime? resendAvailableAt;

  /// Clock value of the last tick; the countdowns derive from it.
  final DateTime? now;
  final int? remainingAttempts;
  final Failure? failure;

  /// The submitted code was not exactly 6 digits (Req 6.6).
  final bool codeInvalid;

  bool get busy =>
      status == OnboardingStatus.loadingProfile ||
      status == OnboardingStatus.requestingCode ||
      status == OnboardingStatus.verifying;

  bool get codeIssued => expiresAt != null;

  /// Seconds until the code expires; null before a code is issued.
  int? get expiresInSeconds => (expiresAt == null || now == null)
      ? null
      : resendRemainingSeconds(now!, expiresAt!);

  /// Seconds until resend is allowed; 0 when allowed (Req 6.4).
  int get resendInSeconds => (resendAvailableAt == null || now == null)
      ? 0
      : resendRemainingSeconds(now!, resendAvailableAt!);

  /// Resend/request action enabled (Req 6.4).
  bool get canRequestCode => !busy && resendInSeconds == 0;

  /// Code is expired or unusable: the UI offers a new code (Req 6.8).
  bool get offerNewCode =>
      failure is CodeExpiredFailure ||
      failure is CodeNotFoundFailure ||
      failure is CodeAttemptsExceededFailure ||
      (expiresInSeconds != null && expiresInSeconds == 0);

  @override
  List<Object?> get props => [
        status,
        profile,
        expiresAt,
        resendAvailableAt,
        now,
        remainingAttempts,
        failure,
        codeInvalid,
      ];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

class OnboardingBloc extends Bloc<OnboardingEvent, OnboardingState> {
  OnboardingBloc({
    required UsersRepository repository,
    DateTime Function()? clock,
    this.tickInterval = const Duration(seconds: 1),
    UserProfile? initialProfile,
  })  : _repo = repository,
        _clock = clock ?? DateTime.now,
        super(OnboardingState(profile: initialProfile)) {
    on<ProfileRequested>(_onProfile);
    on<CodeRequested>(_onCodeRequested);
    on<CodeSubmitted>(_onSubmitted);
    on<Tick>(_onTick);
  }

  final UsersRepository _repo;
  final DateTime Function() _clock;
  final Duration tickInterval;
  Timer? _timer;

  Future<void> _onProfile(
      ProfileRequested e, Emitter<OnboardingState> emit) async {
    emit(OnboardingState(
      status: OnboardingStatus.loadingProfile,
      profile: state.profile,
      expiresAt: state.expiresAt,
      resendAvailableAt: state.resendAvailableAt,
      now: _clock().toUtc(),
    ));
    try {
      final p = await _repo.getMe();
      emit(_with(status: OnboardingStatus.idle, profile: p));
    } on Failure catch (f) {
      emit(_with(status: OnboardingStatus.idle, failure: f));
    }
  }

  Future<void> _onCodeRequested(
      CodeRequested e, Emitter<OnboardingState> emit) async {
    final now = _clock().toUtc();
    if (state.busy || !canResend(now, state.resendAvailableAt ?? now)) {
      return; // Resend disabled while counting down (Req 6.4).
    }
    emit(_with(status: OnboardingStatus.requestingCode, now: now));
    try {
      final issue = await _repo.requestWhatsappCode();
      emit(OnboardingState(
        status: OnboardingStatus.idle,
        profile: state.profile,
        expiresAt: issue.expiresAt,
        resendAvailableAt: issue.resendAvailableAt,
        now: _clock().toUtc(),
      ));
      _startTimer();
    } on AlreadyVerifiedFailure {
      await _refreshAndFinish(emit);
    } on RateLimitedFailure catch (f) {
      final n = _clock().toUtc();
      final wait = f.retryAfterSeconds;
      emit(_with(
        status: OnboardingStatus.idle,
        now: n,
        failure: f,
        resendAvailableAt: wait == null ? null : n.add(Duration(seconds: wait)),
      ));
      if (wait != null) _startTimer();
    } on Failure catch (f) {
      emit(_with(status: OnboardingStatus.idle, failure: f));
    }
  }

  Future<void> _onSubmitted(
      CodeSubmitted e, Emitter<OnboardingState> emit) async {
    if (state.busy) return;
    final code = e.code.trim();
    if (!isValidVerificationCode(code)) {
      emit(_with(
          status: OnboardingStatus.idle, codeInvalid: true, clearFailure: true));
      return; // Req 6.6: no API call.
    }
    emit(_with(status: OnboardingStatus.verifying, clearFailure: true));
    try {
      await _repo.verifyWhatsappCode(code);
      UserProfile? p = state.profile?.copyWith(whatsappVerified: true);
      try {
        p = await _repo.getMe();
      } on Failure {
        // Keep the locally updated profile.
      }
      _timer?.cancel();
      emit(OnboardingState(
        status: OnboardingStatus.verified,
        profile: p,
        now: _clock().toUtc(),
      ));
    } on AlreadyVerifiedFailure {
      await _refreshAndFinish(emit);
    } on CodeIncorrectFailure catch (f) {
      emit(_with(
        status: OnboardingStatus.idle,
        failure: f,
        remainingAttempts: f.remainingAttempts,
      ));
    } on Failure catch (f) {
      emit(_with(status: OnboardingStatus.idle, failure: f));
    }
  }

  void _onTick(Tick e, Emitter<OnboardingState> emit) {
    final now = _clock().toUtc();
    emit(_with(now: now));
    final pending = (state.expiresAt != null && state.expiresAt!.isAfter(now)) ||
        (state.resendAvailableAt != null &&
            state.resendAvailableAt!.isAfter(now));
    if (!pending) _timer?.cancel();
  }

  Future<void> _refreshAndFinish(Emitter<OnboardingState> emit) async {
    UserProfile? p = state.profile?.copyWith(whatsappVerified: true);
    try {
      p = await _repo.getMe();
    } on Failure {
      // Keep the locally updated profile.
    }
    _timer?.cancel();
    emit(OnboardingState(
      status: OnboardingStatus.alreadyVerified,
      profile: p,
      now: _clock().toUtc(),
    ));
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(tickInterval, (_) {
      if (!isClosed) add(const Tick());
    });
  }

  OnboardingState _with({
    OnboardingStatus? status,
    UserProfile? profile,
    DateTime? now,
    DateTime? resendAvailableAt,
    int? remainingAttempts,
    Failure? failure,
    bool clearFailure = false,
    bool? codeInvalid,
  }) {
    return OnboardingState(
      status: status ?? state.status,
      profile: profile ?? state.profile,
      expiresAt: state.expiresAt,
      resendAvailableAt: resendAvailableAt ?? state.resendAvailableAt,
      now: now ?? state.now,
      remainingAttempts: clearFailure
          ? null
          : (remainingAttempts ?? state.remainingAttempts),
      failure: clearFailure ? null : (failure ?? state.failure),
      codeInvalid: codeInvalid ?? false,
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

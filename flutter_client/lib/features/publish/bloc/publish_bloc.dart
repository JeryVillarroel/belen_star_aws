import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';

/// Max wait for poster and report generation (Req 14.4).
const Duration kGenerationTimeout = Duration(seconds: 30);

sealed class PublishEvent extends Equatable {
  const PublishEvent();
  @override
  List<Object?> get props => const [];
}

class PosterRequested extends PublishEvent {
  const PosterRequested();
}

class ReportRequested extends PublishEvent {
  const ReportRequested();
}

class PublishSubmitted extends PublishEvent {
  const PublishSubmitted(this.channels);
  final List<Channel> channels;
  @override
  List<Object?> get props => [channels];
}

class RetryRequested extends PublishEvent {
  const RetryRequested(this.channel);
  final Channel channel;
  @override
  List<Object?> get props => [channel];
}

enum AsyncPhase { idle, loading, ready, error }

/// Error of poster or report generation: message plus the `step` when sent.
class StepError extends Equatable {
  const StepError({required this.message, this.step});
  final String message;
  final String? step;
  @override
  List<Object?> get props => [message, step];
}

class PublishState extends Equatable {
  const PublishState({
    this.poster,
    this.posterPhase = AsyncPhase.idle,
    this.posterError,
    this.report,
    this.reportPhase = AsyncPhase.idle,
    this.reportError,
    this.results = const {},
    this.publishing = false,
    this.retrying = const {},
    this.publishHidden = false,
    this.conflict = false,
    this.failure,
  });

  final PosterResult? poster;
  final AsyncPhase posterPhase;
  final StepError? posterError;
  final ReportResult? report;
  final AsyncPhase reportPhase;
  final StepError? reportError;

  /// One result per channel; a retry replaces only its own entry (Req 14.9).
  final Map<Channel, PublishResult> results;
  final bool publishing;
  final Set<Channel> retrying;

  /// Set after HTTP 409: publish and retry actions are hidden (Req 14.10).
  final bool publishHidden;

  /// True after a 409; the UI shows that found or closed cases cannot be published.
  final bool conflict;

  /// Last publish or retry failure other than 409 (message plus manual retry).
  final Failure? failure;

  PublishState copyWith({
    PosterResult? poster,
    AsyncPhase? posterPhase,
    StepError? Function()? posterError,
    ReportResult? report,
    AsyncPhase? reportPhase,
    StepError? Function()? reportError,
    Map<Channel, PublishResult>? results,
    bool? publishing,
    Set<Channel>? retrying,
    bool? publishHidden,
    bool? conflict,
    Failure? Function()? failure,
  }) =>
      PublishState(
        poster: poster ?? this.poster,
        posterPhase: posterPhase ?? this.posterPhase,
        posterError: posterError != null ? posterError() : this.posterError,
        report: report ?? this.report,
        reportPhase: reportPhase ?? this.reportPhase,
        reportError: reportError != null ? reportError() : this.reportError,
        results: results ?? this.results,
        publishing: publishing ?? this.publishing,
        retrying: retrying ?? this.retrying,
        publishHidden: publishHidden ?? this.publishHidden,
        conflict: conflict ?? this.conflict,
        failure: failure != null ? failure() : this.failure,
      );

  @override
  List<Object?> get props => [
        poster,
        posterPhase,
        posterError,
        report,
        reportPhase,
        reportError,
        results,
        publishing,
        retrying,
        publishHidden,
        conflict,
        failure,
      ];
}

/// Poster, report, publish, and per-channel retry (Req 14). Never retries on
/// its own (Req 14.12): every call starts from a user event.
class PublishBloc extends Bloc<PublishEvent, PublishState> {
  PublishBloc({
    required PublishRepository repository,
    required this.caseId,
    required CaseCapabilities capabilities,
    Map<Channel, PublishResult> initialResults = const {},
    this._timeout = kGenerationTimeout,
    String Function()? languageCode,
  })  : _lang = languageCode ?? _defaultLang,
        _repo = repository,
        _caps = capabilities,
        super(PublishState(results: initialResults)) {
    on<PosterRequested>(_onPoster);
    on<ReportRequested>(_onReport);
    on<PublishSubmitted>(_onPublish);
    on<RetryRequested>(_onRetry);
  }

  final PublishRepository _repo;
  final String caseId;
  final CaseCapabilities _caps;
  final Duration _timeout;

  /// Reads the current app language when a poster or report is requested.
  final String Function() _lang;

  static String _defaultLang() => 'es';

  StepError _stepError(Failure f) =>
      StepError(message: f.message, step: f is ServerFailure ? f.step : null);

  Future<void> _onPoster(
      PosterRequested e, Emitter<PublishState> emit) async {
    if (!_caps.canPosterReport || state.posterPhase == AsyncPhase.loading) {
      return;
    }
    emit(state.copyWith(
        posterPhase: AsyncPhase.loading, posterError: () => null));
    try {
      final p = await _repo.poster(caseId, lang: _lang()).timeout(_timeout,
          onTimeout: () => throw const TimeoutFailure());
      emit(state.copyWith(poster: p, posterPhase: AsyncPhase.ready));
    } on Failure catch (f) {
      emit(state.copyWith(
          posterPhase: AsyncPhase.error, posterError: () => _stepError(f)));
    }
  }

  Future<void> _onReport(
      ReportRequested e, Emitter<PublishState> emit) async {
    if (!_caps.canPosterReport || state.reportPhase == AsyncPhase.loading) {
      return;
    }
    emit(state.copyWith(
        reportPhase: AsyncPhase.loading, reportError: () => null));
    try {
      final r = await _repo.report(caseId, lang: _lang()).timeout(_timeout,
          onTimeout: () => throw const TimeoutFailure());
      emit(state.copyWith(report: r, reportPhase: AsyncPhase.ready));
    } on Failure catch (f) {
      emit(state.copyWith(
          reportPhase: AsyncPhase.error, reportError: () => _stepError(f)));
    }
  }

  bool get _publishAllowed => _caps.canPublish && !state.publishHidden;

  Future<void> _onPublish(
      PublishSubmitted e, Emitter<PublishState> emit) async {
    if (!_publishAllowed || state.publishing) return;
    final names = e.channels.map((c) => c.name).toList();
    if (!isValidChannelSelection(names)) return;
    emit(state.copyWith(publishing: true, failure: () => null));
    try {
      final res = await _repo.publish(caseId, e.channels, lang: _lang());
      var merged = state.results;
      for (final r in res.values) {
        merged = replaceChannelResult(merged, r.channel, r);
      }
      emit(state.copyWith(results: merged, publishing: false));
    } on ConflictFailure {
      emit(state.copyWith(
          publishing: false, publishHidden: true, conflict: true));
    } on Failure catch (f) {
      emit(state.copyWith(publishing: false, failure: () => f));
    }
  }

  Future<void> _onRetry(
      RetryRequested e, Emitter<PublishState> emit) async {
    if (state.publishHidden ||
        state.retrying.contains(e.channel) ||
        !_caps.canRetry(state.results[e.channel]?.status.wire)) {
      return;
    }
    emit(state.copyWith(
        retrying: {...state.retrying, e.channel}, failure: () => null));
    try {
      final r = await _repo.retry(caseId, e.channel, lang: _lang());
      emit(state.copyWith(
        results: replaceChannelResult(state.results, e.channel, r),
        retrying: {...state.retrying}..remove(e.channel),
      ));
    } on ConflictFailure {
      emit(state.copyWith(
        retrying: {...state.retrying}..remove(e.channel),
        publishHidden: true,
        conflict: true,
      ));
    } on Failure catch (f) {
      emit(state.copyWith(
        retrying: {...state.retrying}..remove(e.channel),
        failure: () => f,
      ));
    }
  }
}

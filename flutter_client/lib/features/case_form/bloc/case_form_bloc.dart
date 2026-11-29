import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/cases/presentation/case_edit_screen.dart'
    show readEditForm;

// Events ---------------------------------------------------------------------

sealed class CaseFormEvent extends Equatable {
  const CaseFormEvent();
  @override
  List<Object?> get props => const [];
}

/// A confirmed Case_Token arrived from the verification step (Req 10.4).
class CaseTokenReceived extends CaseFormEvent {
  const CaseTokenReceived(this.token);
  final CaseToken token;
  @override
  List<Object?> get props => [token];
}

/// The user submits the form with its raw text [values] (Req 10.10, 10.11).
class CaseFormSubmitted extends CaseFormEvent {
  const CaseFormSubmitted(this.values, {this.urgentMedication = false});
  final Map<String, String> values;
  final bool urgentMedication;
  @override
  List<Object?> get props => [values, urgentMedication];
}

/// The token expiry instant was reached (Req 10.15).
class CaseTokenExpired extends CaseFormEvent {
  const CaseTokenExpired();
}

// State ----------------------------------------------------------------------

enum CaseFormStatus { editing, submitting, created }

/// Why the user is back at the code step.
enum CaseFormNotice { none, tokenExpired, tokenRejected }

class CaseFormState extends Equatable {
  const CaseFormState({
    this.status = CaseFormStatus.editing,
    this.hasToken = false,
    this.tokenExpiresAt,
    this.fieldErrors = const {},
    this.serverErrors = const {},
    this.failure,
    this.notice = CaseFormNotice.none,
    this.noticeId = 0,
    this.createdCaseId,
    this.formValues = const {},
  });

  final CaseFormStatus status;
  final bool hasToken;
  final DateTime? tokenExpiresAt;

  /// Client validation error codes by field (Req 10.10).
  final Map<String, String> fieldErrors;

  /// HTTP 400 messages by field name, as sent by the API (Req 10.14).
  final Map<String, String> serverErrors;

  /// Non-validation failure of the last submit.
  final Failure? failure;
  final CaseFormNotice notice;
  final int noticeId;
  final String? createdCaseId;

  /// Last submitted values, kept until a 201 (Req 10.13, 10.15).
  final Map<String, dynamic> formValues;

  bool get submitting => status == CaseFormStatus.submitting;
  bool get created => status == CaseFormStatus.created;

  /// The code step is shown whenever there is no usable token.
  bool get needsCode => !created && !hasToken;

  @override
  List<Object?> get props => [
        status,
        hasToken,
        tokenExpiresAt,
        fieldErrors,
        serverErrors,
        failure,
        notice,
        noticeId,
        createdCaseId,
        formValues,
      ];
}

// Bloc -----------------------------------------------------------------------

class CaseFormBloc extends Bloc<CaseFormEvent, CaseFormState> {
  CaseFormBloc({
    required CaseRegistrationRepository repository,
    DateTime Function()? clock,
    String Function()? languageCode,
  })  : _repo = repository,
        _clock = clock ?? DateTime.now,
        _lang = languageCode ?? _defaultLang,
        super(const CaseFormState()) {
    on<CaseTokenReceived>(_onToken);
    on<CaseFormSubmitted>(_onSubmitted);
    on<CaseTokenExpired>(_onExpired);
  }

  final CaseRegistrationRepository _repo;
  final DateTime Function() _clock;

  /// Reads the current app language when the case is submitted.
  final String Function() _lang;

  static String _defaultLang() => 'es';

  /// Case_Token lifecycle state. Memory only (Req 10.16).
  CaseTokenState _ts = const CaseTokenState();
  String? _tokenValue;
  Timer? _expiryTimer;

  void _onToken(CaseTokenReceived e, Emitter<CaseFormState> emit) {
    _ts = caseTokenReduce(_ts, TokenConfirmed(e.token.value, e.token.expiresAt));
    _tokenValue = e.token.value;
    _scheduleExpiry(e.token.expiresAt);
    emit(_snapshot(notice: CaseFormNotice.none));
  }

  Future<void> _onSubmitted(
      CaseFormSubmitted e, Emitter<CaseFormState> emit) async {
    if (state.submitting || state.created) return;
    _ts = _ts.copyWith(formValues: {...e.values, '_urgent': e.urgentMedication});
    final now = _clock();
    final result = readEditForm(e.values, e.urgentMedication, now);
    if (result.data == null) {
      // Invalid form: show every invalid field, no API call (Req 10.8, 10.10).
      emit(_snapshot(fieldErrors: result.errors));
      return;
    }
    final expiry = _ts.expiresAt;
    if (_tokenValue == null || expiry == null || !now.toUtc().isBefore(expiry)) {
      _discardToken(const TokenExpiryReached());
      emit(_snapshot(notice: CaseFormNotice.tokenExpired, bumpNotice: true));
      return;
    }
    emit(_snapshot(status: CaseFormStatus.submitting));
    try {
      final id = await _repo.createCase(result.data!, _tokenValue!, lang: _lang());
      _expiryTimer?.cancel();
      _tokenValue = null;
      _ts = caseTokenReduce(_ts, const SubmitCreated());
      emit(CaseFormState(
        status: CaseFormStatus.created,
        createdCaseId: id,
      ));
    } on CaseTokenRequiredFailure {
      _rejected(emit);
    } on CaseTokenInvalidFailure {
      _rejected(emit);
    } on ValidationFailure catch (f) {
      // Keep the token and allow resubmission until it expires (Req 10.14).
      _ts = caseTokenReduce(_ts, const SubmitInvalid());
      emit(_snapshot(
        status: CaseFormStatus.editing,
        serverErrors: f.fieldErrors,
        failure: f.fieldErrors.isEmpty ? f : null,
      ));
    } on Failure catch (f) {
      emit(_snapshot(status: CaseFormStatus.editing, failure: f));
    }
  }

  void _rejected(Emitter<CaseFormState> emit) {
    _discardToken(const SubmitTokenRejected());
    emit(_snapshot(notice: CaseFormNotice.tokenRejected, bumpNotice: true));
  }

  void _onExpired(CaseTokenExpired e, Emitter<CaseFormState> emit) {
    if (state.created || !state.hasToken) return;
    _discardToken(const TokenExpiryReached());
    emit(_snapshot(notice: CaseFormNotice.tokenExpired, bumpNotice: true));
  }

  void _discardToken(CaseTokenEvent event) {
    _expiryTimer?.cancel();
    _tokenValue = null;
    _ts = caseTokenReduce(_ts, event);
  }

  void _scheduleExpiry(DateTime expiresAt) {
    _expiryTimer?.cancel();
    final wait = expiresAt.toUtc().difference(_clock().toUtc());
    _expiryTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (!isClosed) add(const CaseTokenExpired());
    });
  }

  CaseFormState _snapshot({
    CaseFormStatus? status,
    Map<String, String>? fieldErrors,
    Map<String, String>? serverErrors,
    Failure? failure,
    CaseFormNotice? notice,
    bool bumpNotice = false,
  }) =>
      CaseFormState(
        status: status ?? CaseFormStatus.editing,
        hasToken: _tokenValue != null,
        tokenExpiresAt: _ts.expiresAt,
        fieldErrors: fieldErrors ?? const {},
        serverErrors: serverErrors ?? const {},
        failure: failure,
        notice: notice ?? (_tokenValue == null ? state.notice : CaseFormNotice.none),
        noticeId: bumpNotice ? state.noticeId + 1 : state.noticeId,
        formValues: _ts.formValues,
      );

  @override
  Future<void> close() {
    _expiryTimer?.cancel();
    return super.close();
  }
}

// Flow tests for case verification and form submission.
// Validates: Requirements 10.11, 10.12, 10.13, 10.14, 10.15, 10.16
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/case_form/bloc/case_form_bloc.dart';
import 'package:belen_star/features/case_form/bloc/case_verification_bloc.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';

class _Repo implements CaseRegistrationRepository {
  Object? createError;
  Object? confirmError;
  int createCalls = 0;
  String? lastToken;
  final DateTime now;
  _Repo(this.now);

  @override
  Future<CodeIssue> requestCode() async => CodeIssue(
      expiresAt: now.add(const Duration(minutes: 5)),
      resendAvailableAt: now.add(const Duration(seconds: 60)));

  @override
  Future<CaseToken> confirmCode(String code) async {
    if (confirmError != null) throw confirmError!;
    return CaseToken(
        value: 'tok-$code', expiresAt: now.add(const Duration(minutes: 10)));
  }

  @override
  Future<String> createCase(CaseData data, String caseToken,
      {String lang = 'es'}) async {
    createCalls++;
    lastToken = caseToken;
    if (createError != null) throw createError!;
    return 'case-1';
  }
}

Map<String, String> _values() => {
      'fullName': 'Ana Perez',
      'age': '30',
      'gender': 'F',
      'lastSeenAt': '2020-01-01 10:00',
      'lat': '4.6',
      'lon': '-74.0',
      'address': 'Calle 1',
      'clothing': 'Red coat',
      'contactFullName': 'Maria',
      'contactPhone': '+573001112233',
      'contactEmail': 'm@example.com',
      'policeReportStatus': 'NO_REPORTADO',
    };

void main() {
  final t0 = DateTime.utc(2024, 1, 1, 12);
  late _Repo repo;
  late CaseFormBloc bloc;

  setUp(() {
    repo = _Repo(t0);
    bloc = CaseFormBloc(repository: repo, clock: () => t0);
  });
  tearDown(() => bloc.close());

  Future<void> settle() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> withToken() async {
    bloc.add(CaseTokenReceived(CaseToken(
        value: 'tok', expiresAt: t0.add(const Duration(minutes: 10)))));
    await settle();
  }

  group('POST /cases outcomes', () {
    test('201 sends the token, exposes case id, clears token and form',
        () async {
      await withToken();
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      expect(repo.lastToken, 'tok');
      expect(repo.createCalls, 1);
      expect(bloc.state.created, isTrue);
      expect(bloc.state.createdCaseId, 'case-1');
      expect(bloc.state.hasToken, isFalse);
      expect(bloc.state.formValues, isEmpty);
    });

    test('400 keeps the token and allows resubmission', () async {
      repo.createError = const ValidationFailure(
          message: 'bad', fieldErrors: {'person.fullName': 'too short'});
      await withToken();
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      expect(bloc.state.hasToken, isTrue);
      expect(bloc.state.serverErrors, {'person.fullName': 'too short'});
      expect(bloc.state.formValues['fullName'], 'Ana Perez');
      expect(bloc.state.created, isFalse);

      repo.createError = null;
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      expect(repo.createCalls, 2);
      expect(repo.lastToken, 'tok');
      expect(bloc.state.created, isTrue);
    });

    test('403 CASE_TOKEN_REQUIRED discards token and keeps form values',
        () async {
      repo.createError = const CaseTokenRequiredFailure(message: 'x');
      await withToken();
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      expect(bloc.state.hasToken, isFalse);
      expect(bloc.state.needsCode, isTrue);
      expect(bloc.state.notice, CaseFormNotice.tokenRejected);
      expect(bloc.state.formValues['fullName'], 'Ana Perez');
      expect(bloc.state.formValues['contactEmail'], 'm@example.com');
    });

    test('403 CASE_TOKEN_INVALID discards token and keeps form values',
        () async {
      repo.createError = const CaseTokenInvalidFailure(message: 'x');
      await withToken();
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      expect(bloc.state.hasToken, isFalse);
      expect(bloc.state.needsCode, isTrue);
      expect(bloc.state.notice, CaseFormNotice.tokenRejected);
      expect(bloc.state.formValues['address'], 'Calle 1');
    });

    test('after a rejection a new token lets the user submit again', () async {
      repo.createError = const CaseTokenInvalidFailure(message: 'x');
      await withToken();
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      repo.createError = null;
      bloc.add(CaseTokenReceived(CaseToken(
          value: 'tok2', expiresAt: t0.add(const Duration(minutes: 10)))));
      await settle();
      bloc.add(CaseFormSubmitted(_values()));
      await settle();
      expect(repo.lastToken, 'tok2');
      expect(bloc.state.created, isTrue);
    });
  });

  group('token expiry', () {
    test('timer fires at expiry: token discarded, form values kept', () {
      fakeAsync((async) {
        var now = t0;
        final b = CaseFormBloc(repository: repo, clock: () => now);
        b.add(CaseFormSubmitted(_values()));
        async.flushMicrotasks();
        // No token yet: nothing sent, values remembered.
        expect(repo.createCalls, 0);

        b.add(CaseTokenReceived(CaseToken(
            value: 'tok', expiresAt: t0.add(const Duration(minutes: 10)))));
        async.flushMicrotasks();
        expect(b.state.hasToken, isTrue);

        now = t0.add(const Duration(minutes: 9, seconds: 59));
        async.elapse(const Duration(minutes: 9, seconds: 59));
        expect(b.state.hasToken, isTrue);

        now = t0.add(const Duration(minutes: 10));
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();
        expect(b.state.hasToken, isFalse);
        expect(b.state.needsCode, isTrue);
        expect(b.state.notice, CaseFormNotice.tokenExpired);
        expect(b.state.formValues['fullName'], 'Ana Perez');

        b.add(CaseFormSubmitted(_values()));
        async.flushMicrotasks();
        expect(repo.createCalls, 0);
        b.close();
      });
    });
  });

  group('CaseVerificationBloc errors', () {
    late CaseVerificationBloc v;
    setUp(() => v = CaseVerificationBloc(
        repository: repo,
        clock: () => t0,
        tickInterval: const Duration(days: 1)));
    tearDown(() => v.close());

    Future<void> submit(Failure f) async {
      repo.confirmError = f;
      v.add(const CaseCodeSubmitted('123456'));
      await settle();
    }

    test('CODE_INCORRECT exposes remaining attempts', () async {
      await submit(
          const CodeIncorrectFailure(message: 'x', remainingAttempts: 1));
      expect(v.state.failure, isA<CodeIncorrectFailure>());
      expect(v.state.remainingAttempts, 1);
      expect(v.state.token, isNull);
    });

    test('CODE_EXPIRED, CODE_NOT_FOUND and CODE_ATTEMPTS_EXCEEDED surface',
        () async {
      await submit(const CodeExpiredFailure(message: 'x'));
      expect(v.state.failure, isA<CodeExpiredFailure>());
      await submit(const CodeNotFoundFailure(message: 'x'));
      expect(v.state.failure, isA<CodeNotFoundFailure>());
      await submit(const CodeAttemptsExceededFailure(message: 'x'));
      expect(v.state.failure, isA<CodeAttemptsExceededFailure>());
      expect(v.state.status, CaseVerificationStatus.idle);
    });

    test('malformed code makes no API call and sets codeInvalid', () async {
      v.add(const CaseCodeSubmitted('12a456'));
      await settle();
      expect(v.state.codeInvalid, isTrue);
      expect(v.state.token, isNull);
    });

    test('rate limited request exposes wait and blocks resend', () async {
      final limited = _LimitedRepo(t0);
      final v2 = CaseVerificationBloc(
          repository: limited,
          clock: () => t0,
          tickInterval: const Duration(days: 1));
      v2.add(const CaseCodeRequested());
      await settle();
      expect(v2.state.failure, isA<RateLimitedFailure>());
      expect(v2.state.resendInSeconds, 30);
      expect(v2.state.canRequestCode, isFalse);
      await v2.close();
    });

    test('reset clears the confirmed token', () async {
      v.add(const CaseCodeSubmitted('123456'));
      await settle();
      expect(v.state.token, isNotNull);
      v.add(const CaseVerificationReset());
      await settle();
      expect(v.state.token, isNull);
      expect(v.state.status, CaseVerificationStatus.idle);
    });
  });
}

class _LimitedRepo extends _Repo {
  _LimitedRepo(super.now);
  @override
  Future<CodeIssue> requestCode() async => throw const RateLimitedFailure(
      code: 'RESEND_TOO_SOON', message: 'x', retryAfterSeconds: 30);
}

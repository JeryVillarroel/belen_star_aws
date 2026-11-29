import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/case_form/bloc/case_form_bloc.dart';
import 'package:belen_star/features/case_form/bloc/case_verification_bloc.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';

class _FakeRepo implements CaseRegistrationRepository {
  Object? createError;
  int createCalls = 0;
  String? lastToken;
  Object? confirmError;
  final DateTime now;
  _FakeRepo(this.now);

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

Map<String, String> _validValues(DateTime now) => {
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
  final now = DateTime.utc(2024, 1, 1, 12);
  late _FakeRepo repo;
  late CaseFormBloc bloc;

  setUp(() {
    repo = _FakeRepo(now);
    bloc = CaseFormBloc(repository: repo, clock: () => now);
  });
  tearDown(() => bloc.close());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<void> withToken() async {
    bloc.add(CaseTokenReceived(CaseToken(
        value: 'tok', expiresAt: now.add(const Duration(minutes: 10)))));
    await settle();
  }

  test('needs a code until a token arrives', () async {
    expect(bloc.state.needsCode, isTrue);
    await withToken();
    expect(bloc.state.needsCode, isFalse);
  });

  test('invalid form shows errors and does not call the API', () async {
    await withToken();
    bloc.add(const CaseFormSubmitted({}));
    await settle();
    expect(bloc.state.fieldErrors, isNotEmpty);
    expect(repo.createCalls, 0);
    expect(bloc.state.hasToken, isTrue);
  });

  test('201 discards the token and exposes the new case id', () async {
    await withToken();
    bloc.add(CaseFormSubmitted(_validValues(now)));
    await settle();
    await settle();
    expect(repo.lastToken, 'tok');
    expect(bloc.state.created, isTrue);
    expect(bloc.state.createdCaseId, 'case-1');
    expect(bloc.state.hasToken, isFalse);
  });

  test('403 CASE_TOKEN_INVALID discards token and keeps form values', () async {
    repo.createError = const CaseTokenInvalidFailure(message: 'x');
    await withToken();
    bloc.add(CaseFormSubmitted(_validValues(now)));
    await settle();
    await settle();
    expect(bloc.state.needsCode, isTrue);
    expect(bloc.state.notice, CaseFormNotice.tokenRejected);
    expect(bloc.state.formValues['fullName'], 'Ana Perez');
  });

  test('400 keeps the token and shows server errors', () async {
    repo.createError = const ValidationFailure(
        message: 'bad', fieldErrors: {'person.fullName': 'too short'});
    await withToken();
    bloc.add(CaseFormSubmitted(_validValues(now)));
    await settle();
    await settle();
    expect(bloc.state.hasToken, isTrue);
    expect(bloc.state.serverErrors['person.fullName'], 'too short');
    expect(bloc.state.created, isFalse);
  });

  test('expired token is discarded without calling the API', () async {
    await withToken();
    bloc.add(const CaseTokenExpired());
    await settle();
    expect(bloc.state.needsCode, isTrue);
    expect(bloc.state.notice, CaseFormNotice.tokenExpired);
    bloc.add(CaseFormSubmitted(_validValues(now)));
    await settle();
    expect(repo.createCalls, 0);
  });

  group('CaseVerificationBloc', () {
    late CaseVerificationBloc v;
    setUp(() => v = CaseVerificationBloc(
        repository: repo,
        clock: () => now,
        tickInterval: const Duration(days: 1)));
    tearDown(() => v.close());

    test('request issues a code with countdown', () async {
      v.add(const CaseCodeRequested());
      await settle();
      await settle();
      expect(v.state.codeIssued, isTrue);
      expect(v.state.resendInSeconds, 60);
      expect(v.state.canRequestCode, isFalse);
    });

    test('non 6-digit code is rejected locally', () async {
      v.add(const CaseCodeSubmitted('12'));
      await settle();
      expect(v.state.codeInvalid, isTrue);
    });

    test('valid code yields an in-memory token', () async {
      v.add(const CaseCodeSubmitted('123456'));
      await settle();
      await settle();
      expect(v.state.status, CaseVerificationStatus.confirmed);
      expect(v.state.token!.value, 'tok-123456');
    });

    test('incorrect code keeps remaining attempts', () async {
      repo.confirmError =
          const CodeIncorrectFailure(message: 'x', remainingAttempts: 2);
      v.add(const CaseCodeSubmitted('123456'));
      await settle();
      await settle();
      expect(v.state.failure, isA<CodeIncorrectFailure>());
      expect(v.state.remainingAttempts, 2);
    });
  });
}

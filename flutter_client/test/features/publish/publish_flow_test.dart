import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/publish/bloc/publish_bloc.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';

class _Repo implements PublishRepository {
  final List<List<Channel>> publishArgs = [];
  int retryCalls = 0;
  int posterCalls = 0;
  int reportCalls = 0;
  final List<String> langs = [];
  Object? publishError;
  Object? retryError;
  Object? posterError;
  Object? reportError;
  Future<ReportResult>? reportFuture;

  @override
  Future<PosterResult> poster(String caseId, {String lang = 'es'}) async {
    langs.add('poster:$lang');
    posterCalls++;
    if (posterError != null) throw posterError!;
    return const PosterResult(posterUrl: 'https://x/p.png');
  }

  @override
  Future<ReportResult> report(String caseId, {String lang = 'es'}) {
    langs.add('report:$lang');
    reportCalls++;
    if (reportError != null) return Future.error(reportError!);
    return reportFuture!;
  }

  @override
  Future<Map<Channel, PublishResult>> publish(
      String caseId, List<Channel> channels,
      {String lang = 'es'}) async {
    publishArgs.add(channels);
    if (publishError != null) throw publishError!;
    return {
      for (final c in channels)
        c: PublishResult(channel: c, status: PublishStatus.failed),
    };
  }

  @override
  Future<PublishResult> retry(String caseId, Channel channel,
      {String lang = 'es'}) async {
    retryCalls++;
    if (retryError != null) throw retryError!;
    return PublishResult(channel: channel, status: PublishStatus.success);
  }
}

const _caps = CaseCapabilities(
  showMap: true,
  showPublishResults: true,
  canEdit: true,
  canChangeStatus: true,
  canPublish: true,
  canPosterReport: true,
  canUpload: true,
  isOwner: true,
);

PublishBloc _bloc(_Repo r, {Duration? timeout}) => PublishBloc(
      repository: r,
      caseId: 'c1',
      capabilities: _caps,
      timeout: timeout ?? kGenerationTimeout,
    );

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

class _Tokens implements TokenRefresher {
  @override
  String? get idToken => 'tok';
  @override
  bool get canRefresh => false;
  @override
  Future<String> refresh() async => 'tok';
  @override
  void onSessionExpired() {}
}

class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> seen = [];
  final List<Object?> bodies = [];
  final Map<String, Object> responses = {};

  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    seen.add(o);
    bodies.add(o.data);
    final key = '${o.method} ${o.uri.path}';
    final body = responses[key] ?? {};
    return ResponseBody.fromString(jsonEncode(body), 200,
        headers: {
          Headers.contentTypeHeader: ['application/json']
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('PublishBloc flow', () {
    test('publishes a channel subset and stores only those results', () async {
      final r = _Repo();
      final b = _bloc(r);
      b.add(const PublishSubmitted([Channel.facebook, Channel.whatsapp]));
      await _settle();
      expect(r.publishArgs, [
        [Channel.facebook, Channel.whatsapp]
      ]);
      expect(b.state.results.keys.toSet(), {Channel.facebook, Channel.whatsapp});
      expect(b.state.publishing, isFalse);
      await b.close();
    });

    test('per-channel retry replaces one result; failed retry is not repeated',
        () async {
      final r = _Repo();
      final b = _bloc(r);
      b.add(const PublishSubmitted([Channel.facebook, Channel.tiktok]));
      await _settle();
      final tiktok = b.state.results[Channel.tiktok];

      b.add(const RetryRequested(Channel.facebook));
      await _settle();
      expect(r.retryCalls, 1);
      expect(b.state.results[Channel.facebook]!.status, PublishStatus.success);
      expect(b.state.results[Channel.tiktok], tiktok);

      // A retry failure is surfaced and never retried automatically.
      final r2 = _Repo();
      final b2 = _bloc(r2);
      b2.add(const PublishSubmitted([Channel.facebook]));
      await _settle();
      r2.retryError = const ServerFailure(status: 500);
      b2.add(const RetryRequested(Channel.facebook));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(r2.retryCalls, 1);
      expect(r2.publishArgs.length, 1);
      expect(b2.state.failure, isA<ServerFailure>());
      expect(b2.state.results[Channel.facebook]!.status, PublishStatus.failed);
      expect(b2.state.retrying, isEmpty);
      await b.close();
      await b2.close();
    });

    test('publish failure is not retried automatically', () async {
      final r = _Repo()..publishError = const NetworkFailure();
      final b = _bloc(r);
      b.add(const PublishSubmitted([Channel.facebook]));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(r.publishArgs.length, 1);
      expect(b.state.failure, isA<NetworkFailure>());
      expect(b.state.publishHidden, isFalse);
      await b.close();
    });

    test('409 on publish and on retry hides actions', () async {
      final r = _Repo()..publishError = const ConflictFailure(message: 'c');
      final b = _bloc(r);
      b.add(const PublishSubmitted([Channel.facebook]));
      await _settle();
      expect(b.state.publishHidden, isTrue);
      expect(b.state.conflict, isTrue);
      expect(b.state.failure, isNull);
      await b.close();

      final r2 = _Repo();
      final b2 = _bloc(r2);
      b2.add(const PublishSubmitted([Channel.facebook]));
      await _settle();
      r2.retryError = const ConflictFailure(message: 'c');
      b2.add(const RetryRequested(Channel.facebook));
      await _settle();
      expect(b2.state.publishHidden, isTrue);
      b2.add(const RetryRequested(Channel.facebook));
      await _settle();
      expect(r2.retryCalls, 1);
      await b2.close();
    });

    test('poster and report errors surface the 502 step', () async {
      final r = _Repo()
        ..posterError = const ServerFailure(status: 502, step: 'render')
        ..reportError = const ServerFailure(status: 502, step: 'pdf');
      final b = _bloc(r);
      b.add(const PosterRequested());
      b.add(const ReportRequested());
      await _settle();
      expect(b.state.posterPhase, AsyncPhase.error);
      expect(b.state.posterError?.step, 'render');
      expect(b.state.reportPhase, AsyncPhase.error);
      expect(b.state.reportError?.step, 'pdf');
      expect(b.state.posterError?.message, kGenericServerMessage);
      expect(r.posterCalls, 1);
      expect(r.reportCalls, 1);
      await b.close();
    });

    test('poster or report error without step has no step', () async {
      final r = _Repo()..posterError = const ServerFailure(status: 500);
      final b = _bloc(r);
      b.add(const PosterRequested());
      await _settle();
      expect(b.state.posterError?.step, isNull);
      await b.close();
    });

    test('report generation times out after 30 s (fake_async)', () {
      fakeAsync((async) {
        final r = _Repo()..reportFuture = Completer<ReportResult>().future;
        final b = _bloc(r);
        b.add(const ReportRequested());
        async.elapse(const Duration(seconds: 29));
        expect(b.state.reportPhase, AsyncPhase.loading);
        async.elapse(const Duration(seconds: 2));
        expect(b.state.reportPhase, AsyncPhase.error);
        expect(b.state.reportError?.message, kTimeoutMessage);
        expect(r.reportCalls, 1);
        b.close();
        async.flushMicrotasks();
      });
    });
  });

  test('poster and report send the app language after switching it', () async {
    final settings = SettingsCubit(InMemoryKeyValueStore());
    final r = _Repo()..reportFuture = Future.value(ReportResult.fromJson({'reportUrl': 'https://x/r'}));
    final b = PublishBloc(
      repository: r,
      caseId: 'c1',
      capabilities: _caps,
      languageCode: () => settings.state.locale.languageCode,
    );
    await settings.localeChanged(const Locale('es'));
    b.add(const PosterRequested());
    await _settle();
    await settings.localeChanged(const Locale('en'));
    b.add(const PosterRequested());
    b.add(const ReportRequested());
    await _settle();
    expect(r.langs, ['poster:es', 'poster:en', 'report:en']);
    await b.close();
    await settings.close();
  });

  group('ApiPublishRepository request shapes', () {
    late _Adapter a;
    late ApiPublishRepository repo;

    setUp(() {
      a = _Adapter();
      repo = ApiPublishRepository(ApiClient(
          tokens: _Tokens(),
          baseUrl: 'https://api.example.com/prod',
          adapter: a,
          logEnabled: false));
    });

    test('publish POSTs the channel names and parses results', () async {
      a.responses['POST /prod/cases/c1/publish'] = {
        'results': [
          {'channel': 'facebook', 'status': 'success'},
          {'channel': 'tiktok', 'status': 'failed', 'reason': 'x'},
        ]
      };
      final res = await repo.publish('c1', [Channel.facebook, Channel.tiktok]);
      expect(a.seen.single.method, 'POST');
      expect(a.seen.single.uri.path, '/prod/cases/c1/publish');
      expect(a.bodies.single, {
        'channels': ['facebook', 'tiktok']
      });
      expect(res[Channel.facebook]!.status, PublishStatus.success);
      expect(res[Channel.tiktok]!.status, PublishStatus.failed);
    });

    test('retry POSTs to the channel path without a body', () async {
      a.responses['POST /prod/cases/c1/publish/whatsapp/retry'] = {
        'channel': 'whatsapp',
        'status': 'success'
      };
      final r = await repo.retry('c1', Channel.whatsapp);
      expect(a.seen.single.method, 'POST');
      expect(a.seen.single.uri.path, '/prod/cases/c1/publish/whatsapp/retry');
      expect(a.bodies.single, isNull);
      expect(r.channel, Channel.whatsapp);
      expect(r.status, PublishStatus.success);
    });

    test('publish and retry send the normalized lang query', () async {
      a.responses['POST /prod/cases/c1/publish'] = {'results': []};
      a.responses['POST /prod/cases/c1/publish/tiktok/retry'] = {
        'channel': 'tiktok',
        'status': 'success'
      };
      await repo.publish('c1', [Channel.facebook], lang: 'en');
      await repo.publish('c1', [Channel.facebook], lang: 'fr');
      await repo.publish('c1', [Channel.facebook]);
      await repo.retry('c1', Channel.tiktok, lang: 'en');
      await repo.retry('c1', Channel.tiktok, lang: 'xx');
      expect(a.seen.map((o) => o.uri.queryParameters['lang']),
          ['en', 'es', 'es', 'en', 'es']);
    });
    test('createCase sends lang in the body', () async {
      a.responses['POST /prod/cases'] = {'caseId': 'c9'};
      final reg = ApiCaseRegistrationRepository(ApiClient(
          tokens: _Tokens(),
          baseUrl: 'https://api.example.com/prod',
          adapter: a,
          logEnabled: false));
      final data = CaseData.fromJson(const {});
      expect(await reg.createCase(data, 'ct', lang: 'en'), 'c9');
      await reg.createCase(data, 'ct', lang: 'fr');
      await reg.createCase(data, 'ct');
      final langs = [for (final b in a.bodies) (b as Map)['lang']];
      expect(langs, ['en', 'es', 'es']);
      expect((a.bodies.first as Map)['caseToken'], 'ct');
    });    test('poster and report GET the case paths', () async {
      a.responses['GET /prod/cases/c1/poster'] = {'posterUrl': 'https://x/p'};
      a.responses['GET /prod/cases/c1/report'] = {'reportUrl': 'https://x/r'};
      final p = await repo.poster('c1', lang: 'en');
      await repo.report('c1', lang: 'es');
      expect(a.seen.map((o) => o.uri.queryParameters['lang']), ['en', 'es']);
      expect(p.posterUrl, 'https://x/p');
      expect(a.seen.map((o) => '${o.method} ${o.uri.path}'), [
        'GET /prod/cases/c1/poster',
        'GET /prod/cases/c1/report',
      ]);
      expect(a.seen.first.headers['Authorization'], 'tok');
    });
  });
}

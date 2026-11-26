// End-to-end flow tests: the real App wired through AppDependencies, driven
// by one scripted fake HTTP adapter that answers Cognito, the Platform API and
// S3. No request leaves the process.
//
// Validates: Requirements 6.2, 10.12, 12.4, 13.5, 9.11
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/l10n/app_localizations_es.dart';

const String _presignedUrl =
    'https://belen-media.s3.amazonaws.com/cases/case-123/main.jpg'
    '?X-Amz-Signature=abc';

/// One request seen by the fake network.
class _Req {
  _Req(this.method, this.uri, this.headers, this.data);
  final String method;
  final Uri uri;
  final Map<String, dynamic> headers;
  final Object? data;

  /// Path without the API stage prefix (`/prod`).
  String get path => uri.path.replaceFirst(RegExp(r'^/prod'), '');
  String get label => '$method ${uri.host.startsWith('cognito') ? 'COGNITO' : path}';
  Map<String, dynamic> get json => data is Map
      ? Map<String, dynamic>.from(data! as Map)
      : <String, dynamic>{};
}

String _b64(Map<String, Object?> m) =>
    base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');

String _idToken(List<String> groups, DateTime exp) => '${_b64({'alg': 'none'})}.'
    '${_b64({
      'sub': 'sub-1',
      'cognito:groups': groups,
      'exp': exp.millisecondsSinceEpoch ~/ 1000,
    })}.sig';

/// Scripted backend: Cognito, Platform API and S3 in one adapter.
class _Backend implements HttpClientAdapter {
  _Backend({this.groups = const ['Denunciante'], this.verified = false});

  final List<String> groups;
  bool verified;
  final List<_Req> requests = <_Req>[];
  final List<Map<String, dynamic>> sightings = <Map<String, dynamic>>[];
  int _sightingCounter = 0;

  Iterable<String> get labels => requests.map((r) => r.label);
  _Req last(String label) => requests.lastWhere((r) => r.label == label);
  bool saw(String label) => requests.any((r) => r.label == label);

  Map<String, dynamic> get _profile => {
        'userSub': 'sub-1',
        'fullName': 'Ana Perez',
        'email': 'ana@example.com',
        'phone': '+50255512345',
        'country': 'GT',
        'profile': groups.first,
        'status': 'ACTIVE',
        'whatsappVerified': verified,
      };

  Map<String, dynamic> get _caseRecord => CaseRecord(
        caseId: 'case-1',
        ownerSub: 'sub-1',
        status: 'ACTIVO',
        createdAt: DateTime.utc(2024, 1, 2),
        updatedAt: DateTime.utc(2024, 1, 2),
        data: CaseData(
          fullName: 'Luis Gomez',
          age: 9,
          gender: 'M',
          lastSeenAt: DateTime.utc(2024, 1, 1, 10),
          lat: 14.6349,
          lon: -90.5069,
          address: 'Zona 1',
          clothing: 'Camisa roja',
          contact: const ComplainantContact(
              fullName: 'Ana Perez',
              phone: '+50255512345',
              email: 'ana@example.com'),
        ),
      ).toJson();

  static String _in(Duration d) =>
      DateTime.now().toUtc().add(d).toIso8601String();

  (int, Object?) _route(_Req r) {
    if (r.uri.host.startsWith('cognito')) {
      final exp = DateTime.now().add(const Duration(hours: 1));
      return (
        200,
        {
          'AuthenticationResult': {
            'IdToken': _idToken(groups, exp),
            'AccessToken': 'access',
            'RefreshToken': 'refresh',
            'ExpiresIn': 3600,
          },
        }
      );
    }
    if (r.uri.host.endsWith('s3.amazonaws.com')) return (200, '');
    switch (r.label) {
      case 'GET /users/me':
        return (200, _profile);
      case 'POST /users/me/whatsapp/code':
      case 'POST /cases/verification/request':
        return (
          200,
          {
            'expiresAt': _in(const Duration(minutes: 5)),
            'resendAvailableAt': _in(const Duration(seconds: 60)),
          }
        );
      case 'POST /users/me/whatsapp/verify':
        verified = true;
        return (200, <String, Object?>{});
      case 'POST /cases/verification/confirm':
        return (
          200,
          {
            'caseToken': 'case-token-xyz',
            'expiresAt': _in(const Duration(minutes: 10)),
          }
        );
      case 'POST /cases':
        return (201, {'caseId': 'case-123'});
      case 'POST /cases/case-123/media-upload-url':
        return (200, {'uploadUrl': _presignedUrl, 'key': 'cases/case-123/main.jpg'});
      case 'POST /cases/case-123/media':
        return (200, <String, Object?>{});
      case 'POST /sightings/media-upload-url':
        return (
          200,
          {
            'uploadUrl':
                'https://belen-media.s3.amazonaws.com/sightings/s1.jpg?sig=1',
            'key': 'sightings/s1.jpg',
          }
        );
      case 'GET /cases/case-1':
        return (200, _caseRecord);
      case 'GET /cases/case-1/sightings':
        return (200, {'items': sightings});
      case 'POST /cases/case-1/sightings':
        final b = r.json;
        final id = 'sig-${++_sightingCounter}';
        sightings.add({
          'sightingId': id,
          'location': b['location'],
          'description': b['description'],
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'reporter': b['reporter'],
          'mediaKeys': b['mediaKeys'],
        });
        return (201, {'sightingId': id});
    }
    return (404, {'message': 'unscripted ${r.label}'});
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final req = _Req(options.method, options.uri,
        Map<String, dynamic>.from(options.headers), options.data);
    requests.add(req);
    final (status, body) = _route(req);
    return ResponseBody.fromString(
      body is String ? body : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [
          body is String ? 'text/plain' : 'application/json'
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NoLocation implements LocationProvider {
  @override
  Future<GeoPoint?> current() async => null;
}

Session _session(List<String> groups) {
  final exp = DateTime.now().add(const Duration(hours: 1));
  return Session(
      idToken: _idToken(groups, exp),
      accessToken: 'a',
      refreshToken: 'r',
      expiresAt: exp);
}

Future<void> _pumpApp(
  WidgetTester t,
  _Backend backend, {
  Session? session,
  Size size = const Size(1400, 900),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = InMemoryKeyValueStore({
    // Default locale is English; these flows assert Spanish text.
    'bs.locale': 'es',
    if (session != null) SessionStore.storageKey: jsonEncode(session.toJson()),
  });
  final deps = AppDependencies.create(
    store: store,
    adapter: backend,
    browserMetadata: FakeBrowserMetadata(),
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  await _flush(t);
  // Dispose the tree so periodic timers (inactivity, countdowns) are stopped.
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
  });
}

/// Pumps in small steps. `pumpAndSettle` cannot be used on screens with a
/// ticking countdown, because they schedule a frame every second.
Future<void> _flush(WidgetTester t, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

GoRouter _router(WidgetTester t) =>
    GoRouter.of(t.element(find.byType(Scaffold).first));

String _location(WidgetTester t) =>
    _router(t).routeInformationProvider.value.uri.path;

final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==');

PickedMedia _photo(String name) =>
    PickedMedia(name: name, mimeType: 'image/jpeg', bytes: _png);

/// Selects [file] in the first media section on screen and presses upload.
Future<MediaUploadBloc> _uploadFirstSection(
    WidgetTester t, PickedMedia file) async {
  final section = find.byType(MediaUploadSection).first;
  final bloc = t.element(section).read<MediaUploadBloc>();
  bloc.add(FilesSelected([file]));
  await _flush(t, 3);
  await t.tap(find.descendant(
      of: section, matching: find.text(AppLocalizationsEs().mediaUpload)));
  await _flush(t, 20);
  return bloc;
}

void main() {
  final es = AppLocalizationsEs();

  testWidgets(
      'login -> onboarding -> verify -> home -> create case -> media upload',
      (t) async {
    final backend = _Backend(verified: false);
    // Tall viewport so the whole case form is built (it is a lazy ListView).
    await _pumpApp(t, backend, size: const Size(1400, 5000));

    // --- Login (Cognito InitiateAuth) --------------------------------------
    _router(t).go('/login');
    await _flush(t);
    await t.enterText(find.byKey(const Key('login-email')), 'ana@example.com');
    await t.enterText(find.byKey(const Key('login-password')), 'Passw0rd!x');
    await t.tap(find.byKey(const Key('login-submit')));
    await _flush(t, 20);
    expect(backend.saw('POST COGNITO'), isTrue);

    // --- Unverified WhatsApp: redirected to onboarding (Req 6.2) -----------
    expect(backend.saw('GET /users/me'), isTrue);
    expect(backend.last('GET /users/me').headers['Authorization'],
        isNotEmpty);
    expect(_location(t), '/onboarding');
    expect(find.byKey(const Key('onboarding-request')), findsOneWidget);

    // A protected route is also bounced back while unverified.
    _router(t).go('/cases/new');
    await _flush(t);
    expect(_location(t), '/onboarding');

    // --- Request and confirm the WhatsApp code ------------------------------
    await t.tap(find.byKey(const Key('onboarding-request')));
    await _flush(t);
    expect(backend.saw('POST /users/me/whatsapp/code'), isTrue);
    await t.enterText(find.byKey(const Key('onboarding-code')), '123456');
    await t.tap(find.byKey(const Key('onboarding-submit')));
    await _flush(t);
    expect(backend.last('POST /users/me/whatsapp/verify').json,
        {'code': '123456'});
    expect(find.byKey(const Key('onboarding-success')), findsOneWidget);
    // The success animation plays before leaving for home.
    await t.pump(const Duration(milliseconds: 1700));
    await _flush(t);
    expect(_location(t), '/home');

    // --- Open the case form from the navigation -----------------------------
    await t.tap(find.text('Registrar caso').first);
    await _flush(t);
    expect(_location(t), '/cases/new');

    // Code request and confirmation (Req 10.3, 10.4).
    await t.tap(find.byKey(const Key('case-code-request')));
    await _flush(t);
    expect(backend.saw('POST /cases/verification/request'), isTrue);
    await t.enterText(find.byKey(const Key('case-code-input')), '654321');
    await t.tap(find.byKey(const Key('case-code-submit')));
    await _flush(t);
    expect(backend.last('POST /cases/verification/confirm').json,
        {'code': '654321'});

    // --- Fill and submit the form (Req 10.12) --------------------------------
    expect(find.byKey(const Key('case-form-token-countdown')), findsOneWidget);
    for (final e in {
      'fullName': 'Luis Gomez',
      'age': '9',
      'gender': 'M',
      'lastSeenAt': '2024-01-01 10:00',
      'lat': '14.6349',
      'lon': '-90.5069',
      'address': 'Zona 1, Ciudad de Guatemala',
      'clothing': 'Camisa roja',
    }.entries) {
      await t.enterText(find.byKey(Key('case-${e.key}')), e.value);
    }
    await t.tap(find.byKey(const Key('case-form-submit')));
    await _flush(t, 20);

    final create = backend.last('POST /cases');
    expect(create.json['caseToken'], 'case-token-xyz');
    expect((create.json['person'] as Map)['fullName'], 'Luis Gomez');
    expect(((create.json['disappearance'] as Map)['location'] as Map)['lat'],
        14.6349);
    expect((create.json['complainant'] as Map)['email'], 'ana@example.com');
    // 201 -> the flow moves to the media step of the new case.
    expect(_location(t), '/cases/case-123/media');

    // --- Media step: presigned URL, PUT to S3, confirm (Req 12.4) ------------
    final bloc = await _uploadFirstSection(t, _photo('face.jpg'));
    expect(bloc.state.phase, MediaPhase.done);

    final urlReq = backend.last('POST /cases/case-123/media-upload-url');
    expect(urlReq.json,
        {'kind': 'main', 'contentType': 'image/jpeg', 'size': _png.length});
    final put = backend.requests.lastWhere((r) => r.method == 'PUT');
    expect(put.uri.host, 'belen-media.s3.amazonaws.com');
    expect(put.uri.toString(), _presignedUrl);
    expect(put.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('authorization')));
    final confirm = backend.last('POST /cases/case-123/media');
    expect(confirm.json, {'kind': 'main', 'key': 'cases/case-123/main.jpg'});

    // Order: URL request, then the S3 PUT, then the confirmation.
    final order = backend.requests
        .map((r) => r.method == 'PUT' ? 'PUT s3' : r.label)
        .toList();
    expect(
        order.indexOf('POST /cases/case-123/media-upload-url') <
            order.indexOf('PUT s3'),
        isTrue);
    expect(order.indexOf('PUT s3') < order.indexOf('POST /cases/case-123/media'),
        isTrue);
    expect(find.text(es.mediaUploadDone), findsWidgets);
  });

  testWidgets('sighting submit appears as a marker on the Case_Map (owner)',
      (t) async {
    final backend = _Backend(verified: true);
    await _pumpApp(t, backend,
        session: _session(['Denunciante']), size: const Size(1400, 2400));

    // The case map is empty before any sighting.
    _router(t).go('/cases/case-1/follow-up');
    await _flush(t, 20);
    expect(find.byKey(const Key('case-map')), findsOneWidget);
    expect(find.byKey(const Key('map-marker-sig-1')), findsNothing);
    expect(find.byKey(const Key('map-marker-last-seen')), findsOneWidget);

    // --- Submit a sighting (Req 13.5) ---------------------------------------
    _router(t).go('/cases/case-1/sightings/new');
    await _flush(t, 10);
    // Reporter data comes prefilled from the profile (Req 13.2).
    expect(find.widgetWithText(TextField, es.sightingsReporterEmail),
        findsOneWidget);

    // Attach one photo through the real upload bloc (S3 PUT, no confirm).
    final media = await _uploadFirstSection(t, _photo('seen.jpg'));
    expect(media.state.phase, MediaPhase.done);
    expect(media.state.keys, ['sightings/s1.jpg']);

    await t.enterText(find.widgetWithText(TextField, es.sightingsLat), '14.65');
    await t.enterText(find.widgetWithText(TextField, es.sightingsLon), '-90.52');
    await t.enterText(find.widgetWithText(TextField, es.sightingsDescription),
        'Lo vi cerca del parque central con una camisa roja');
    await t.tap(find.text(es.sightingsSubmit));
    await _flush(t, 20);

    final post = backend.last('POST /cases/case-1/sightings');
    expect(post.json['mediaKeys'], ['sightings/s1.jpg']);
    expect((post.json['location'] as Map)['lat'], 14.65);
    expect((post.json['reporter'] as Map)['email'], 'ana@example.com');
    expect(find.text(es.sightingsConfirmTitle), findsOneWidget);
    expect(find.textContaining('sig-1'), findsWidgets);

    // --- The sighting shows up on the Case_Map (Req 9.11) --------------------
    _router(t).go('/cases/case-1/follow-up');
    await _flush(t, 20);
    expect(find.byKey(const Key('map-marker-sig-1')), findsOneWidget);
    expect(find.byKey(const Key('map-list-item-sig-1')), findsOneWidget);
    expect(find.byKey(const Key('map-empty')), findsNothing);
  });

  testWidgets('staff sees an existing sighting as a marker on the Case_Map',
      (t) async {
    final backend = _Backend(groups: const ['Policia'], verified: true)
      ..sightings.add({
        'sightingId': 'sig-9',
        'location': {'lat': 14.66, 'lon': -90.51},
        'description': 'Visto en la terminal',
        'createdAt': DateTime.utc(2024, 1, 3).toIso8601String(),
        'reporter': {'email': 'r@example.com', 'phone': '+50255500000'},
        'mediaKeys': <String>[],
      });
    await _pumpApp(t, backend,
        session: _session(['Policia']), size: const Size(1400, 2400));

    _router(t).go('/cases/case-1/follow-up');
    await _flush(t, 20);
    expect(backend.saw('GET /cases/case-1/sightings'), isTrue);
    expect(find.byKey(const Key('map-marker-sig-9')), findsOneWidget);
  });
}

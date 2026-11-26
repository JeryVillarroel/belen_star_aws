import 'dart:convert';
import 'dart:typed_data';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Adapter that records requests and answers with a queued reply per call.
class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<Object?> bodies = <Object?>[];
  final List<ResponseBody Function()> _queue = <ResponseBody Function()>[];

  void replyJson(Map<String, dynamic> json, {int status = 200}) {
    _queue.add(() => ResponseBody.fromString(jsonEncode(json), status,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>['application/json']
        }));
  }

  void replyEmpty(int status) {
    _queue.add(() => ResponseBody.fromString('', status));
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    bodies.add(options.data);
    return _queue.removeAt(0)();
  }

  @override
  void close({bool force = false}) {}
}

class _Tokens implements TokenRefresher {
  @override
  String? get idToken => 'id-token';
  @override
  bool get canRefresh => false;
  @override
  Future<String> refresh() async => throw StateError('no refresh');
  @override
  void onSessionExpired() {}
}

void main() {
  late _Adapter apiAdapter;
  late _Adapter s3Adapter;
  late MediaUploader uploader;
  final PickedMedia file = PickedMedia(
      name: 'a.jpg',
      mimeType: 'image/jpeg',
      bytes: Uint8List.fromList(<int>[1, 2, 3, 4]));

  setUp(() {
    apiAdapter = _Adapter();
    s3Adapter = _Adapter();
    uploader = MediaUploader(
      api: ApiClient(
          tokens: _Tokens(),
          baseUrl: 'https://api.test',
          adapter: apiAdapter,
          logEnabled: false),
      s3: createS3Dio(adapter: s3Adapter, logEnabled: false),
    );
  });

  void queueUrl(String n) => apiAdapter.replyJson(
      <String, dynamic>{'uploadUrl': 'https://s3.test/put$n', 'key': 'key$n'});

  test('requests presigned URL, PUTs bytes with Content-Type, no Authorization',
      () async {
    queueUrl('1');
    s3Adapter.replyEmpty(200);
    final List<int> progress = <int>[];

    final String key = await uploader.upload(file, MediaKind.caseMain,
        caseId: 'c1', onProgress: progress.add);

    expect(key, 'key1');
    final RequestOptions api = apiAdapter.requests.single;
    expect(api.method, 'POST');
    expect(api.uri.path, '/cases/c1/media-upload-url');
    expect(api.headers['Authorization'], 'id-token');
    expect(api.data, <String, dynamic>{
      'kind': 'main',
      'contentType': 'image/jpeg',
      'size': 4,
    });

    final RequestOptions put = s3Adapter.requests.single;
    expect(put.method, 'PUT');
    expect(put.uri.toString(), 'https://s3.test/put1');
    expect(put.headers['Content-Type'], 'image/jpeg');
    expect(
        put.headers.keys.map((String k) => k.toLowerCase()),
        isNot(contains('authorization')));
    expect(s3Adapter.bodies.single, file.bytes);
    expect(progress.first, 0);
    expect(progress.last, 100);
  });

  test('retries once with a fresh presigned URL after a PUT failure (Req 12.6)',
      () async {
    queueUrl('1');
    queueUrl('2');
    s3Adapter.replyEmpty(500);
    s3Adapter.replyEmpty(200);

    final String key =
        await uploader.upload(file, MediaKind.caseSecondary, caseId: 'c1');

    expect(key, 'key2');
    expect(apiAdapter.requests, hasLength(2));
    expect(s3Adapter.requests.map((RequestOptions r) => r.uri.toString()),
        <String>['https://s3.test/put1', 'https://s3.test/put2']);
    expect(apiAdapter.requests.first.data['kind'], 'secondary');
    for (final RequestOptions r in s3Adapter.requests) {
      expect(r.headers.keys.map((String k) => k.toLowerCase()),
          isNot(contains('authorization')));
    }
  });

  test('second PUT failure surfaces the Failure', () async {
    queueUrl('1');
    queueUrl('2');
    s3Adapter.replyEmpty(500);
    s3Adapter.replyEmpty(500);

    await expectLater(
        uploader.upload(file, MediaKind.caseMain, caseId: 'c1'),
        throwsA(isA<ServerFailure>()));
    expect(s3Adapter.requests, hasLength(2));
    expect(apiAdapter.requests, hasLength(2));
  });

  test('confirm sends one main key', () async {
    apiAdapter.replyJson(<String, dynamic>{});
    await uploader.confirm('c1', MediaKind.caseMain, <String>['k1']);
    final RequestOptions r = apiAdapter.requests.single;
    expect(r.uri.path, '/cases/c1/media');
    expect(r.data, <String, dynamic>{'kind': 'main', 'key': 'k1'});
  });

  test('confirm sends 1 to 10 secondary keys and rejects 0 or 11', () async {
    apiAdapter.replyJson(<String, dynamic>{});
    final List<String> ten = List<String>.generate(10, (int i) => 'k$i');
    await uploader.confirm('c1', MediaKind.caseSecondary, ten);
    expect(apiAdapter.requests.single.data,
        <String, dynamic>{'kind': 'secondary', 'keys': ten});

    expect(() => uploader.confirm('c1', MediaKind.caseSecondary, <String>[]),
        throwsArgumentError);
    expect(
        () => uploader.confirm('c1', MediaKind.caseSecondary,
            List<String>.generate(11, (int i) => 'k$i')),
        throwsArgumentError);
    expect(() => uploader.confirm('c1', MediaKind.caseMain, <String>['a', 'b']),
        throwsArgumentError);
    expect(apiAdapter.requests, hasLength(1));
  });

  test('422 on main confirmation surfaces as a no-face failure (Req 12.7)',
      () async {
    apiAdapter.replyJson(<String, dynamic>{'message': 'no face'}, status: 422);
    Object? caught;
    try {
      await uploader.confirm('c1', MediaKind.caseMain, <String>['k1']);
    } on Object catch (e) {
      caught = e;
    }
    expect(caught, isA<Failure>());
    expect(isNoFaceFailure(caught), isTrue);
  });
}

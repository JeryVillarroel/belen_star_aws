import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';

class _MockUploader extends Mock implements MediaUploader {}

PickedMedia _img(String n, {String mime = 'image/jpeg', int size = 10}) =>
    PickedMedia(name: n, mimeType: mime, bytes: Uint8List(size));

void main() {
  setUpAll(() {
    registerFallbackValue(MediaKind.caseMain);
    registerFallbackValue(_img('x'));
  });

  group('progressPercent', () {
    test('clamps and is monotonic', () {
      expect(progressPercent(0, 100), 0);
      expect(progressPercent(50, 200), 25);
      expect(progressPercent(300, 200), 100);
      expect(progressPercent(5, 0), 0);
      int prev = 0;
      for (int s = 0; s <= 1000; s += 7) {
        final int p = progressPercent(s, 1000);
        expect(p, inInclusiveRange(prev, 100));
        prev = p;
      }
    });
  });

  test('upload rejects invalid file before any API call', () async {
    final MediaUploader u = MediaUploader(
        api: _NoApi(), s3: Dio()); // would throw if touched
    expect(() => u.upload(_img('a.gif', mime: 'image/gif'), MediaKind.caseMain),
        throwsA(isA<MediaValidationException>()));
  });

  test('S3 PUT failure keeps the HTTP status and sends no Authorization',
      () async {
    final _FakeApi api = _FakeApi();
    final _StatusAdapter adapter = _StatusAdapter(403);
    final Dio s3 = Dio()..httpClientAdapter = adapter;
    final MediaUploader u = MediaUploader(api: api, s3: s3);
    await expectLater(
      u.upload(_img('a.png', mime: 'image/png'), MediaKind.sighting),
      throwsA(isA<Failure>().having((f) => f.status, 'status', 403)),
    );
    expect(adapter.requests, isNotEmpty);
    expect(adapter.requests.every((o) => !o.headers.containsKey('Authorization')),
        isTrue);
  });

  group('MediaUploadBloc', () {
    late _MockUploader up;
    setUp(() => up = _MockUploader());

    blocTest<MediaUploadBloc, MediaUploadState>(
      'FilesSelected reports invalid files and keeps valid ones',
      build: () => MediaUploadBloc(
          uploader: up, kind: MediaKind.caseSecondary, caseId: 'c'),
      act: (b) => b.add(FilesSelected(
          <PickedMedia>[_img('ok.png', mime: 'image/png'), _img('bad.txt', mime: 'text/plain')])),
      verify: (b) {
        expect(b.state.items.length, 1);
        expect(b.state.errors.single.fileName, 'bad.txt');
      },
    );

    test('more than 10 secondary files are limited', () async {
      final MediaUploadBloc b = MediaUploadBloc(
          uploader: up, kind: MediaKind.caseSecondary, caseId: 'c');
      b.add(FilesSelected(<PickedMedia>[for (int i = 0; i < 12; i++) _img('f$i.jpg')]));
      await b.stream.first;
      expect(b.state.items.length, 10);
      expect(b.state.errors.length, 2);
      await b.close();
    });

    test('upload then confirm main; 422 shows no face', () async {
      when(() => up.upload(any(), any(),
          caseId: any(named: 'caseId'),
          onProgress: any(named: 'onProgress'))).thenAnswer((i) async {
        (i.namedArguments[#onProgress] as void Function(int))(50);
        return 'cases/c/main/k.jpg';
      });
      when(() => up.confirm(any(), any(), any()))
          .thenThrow(const UnknownFailure(status: 422));
      final MediaUploadBloc b =
          MediaUploadBloc(uploader: up, kind: MediaKind.caseMain, caseId: 'c');
      b.add(FilesSelected(<PickedMedia>[_img('m.jpg')]));
      await b.stream.first;
      b.add(const UploadStarted());
      await b.stream.firstWhere((s) => s.phase == MediaPhase.failed);
      expect(b.state.noFaceDetected, isTrue);
      expect(b.state.items.single.status, UploadItemStatus.uploaded);
      await b.close();
    });

    test('sighting kind skips confirmation and exposes keys', () async {
      when(() => up.upload(any(), any(),
              caseId: any(named: 'caseId'),
              onProgress: any(named: 'onProgress')))
          .thenAnswer((_) async => 'sightings/k.jpg');
      final MediaUploadBloc b =
          MediaUploadBloc(uploader: up, kind: MediaKind.sighting);
      b.add(FilesSelected(<PickedMedia>[_img('s.jpg')]));
      await b.stream.first;
      b.add(const UploadStarted());
      await b.stream.firstWhere((s) => s.phase == MediaPhase.done);
      expect(b.state.keys, <String>['sightings/k.jpg']);
      verifyNever(() => up.confirm(any(), any(), any()));
      await b.close();
    });
  });
}

class _NoApi extends Mock implements ApiClient {}

class _FakeApi extends Mock implements ApiClient {
  @override
  Future<Response<T>> call<T>(
    ApiRoute route, {
    Map<String, String> pathParams = const <String, String>{},
    Map<String, dynamic>? query,
    Object? data,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    bool acceptNotModified = false,
    Duration? timeout,
  }) async =>
      Response<T>(
        requestOptions: RequestOptions(path: '/'),
        data: <String, dynamic>{
          'uploadUrl': 'https://s3.example/put',
          'key': 'sightings/k.png',
        } as T,
      );
}

class _StatusAdapter implements HttpClientAdapter {
  _StatusAdapter(this.status);
  final int status;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString('<Error/>', status);
  }

  @override
  void close({bool force = false}) {}
}

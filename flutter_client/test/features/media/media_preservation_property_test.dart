import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:glados/glados.dart';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';
import 'package:belen_star/core/validation/image_validator.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart' as mb
    show Retry;
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart' hide Retry;
import 'package:belen_star/features/media/data/media_uploader.dart';

// Feature: sighting-image-upload-fix, Property 2: Preservation
// Baseline behavior observed on UNFIXED code. Must pass before and after the fix.

const List<String> _mimes = <String>[
  'image/jpeg',
  'image/png',
  'IMAGE/PNG',
  ' image/jpeg ',
  'image/gif',
  'text/plain',
  'application/pdf',
  'image/webp',
  '',
];

/// Reference oracle for the validator (Req 3.1).
String? _expectedCode(String mime, int size) {
  final String m = mime.trim().toLowerCase();
  if (m != 'image/jpeg' && m != 'image/png') return ValidationCode.invalidType;
  if (size < 1) return ValidationCode.fileEmpty;
  if (size > maxImageBytes) return ValidationCode.fileTooLarge;
  return null;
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

/// Fake API: every request gets a fresh presigned URL and key.
class _FakeApi implements HttpClientAdapter {
  int _n = 0;
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final int n = _n++;
    return ResponseBody.fromString(
        jsonEncode(<String, dynamic>{
          'uploadUrl': 'https://s3.test/put$n',
          'key': 'sightings/pending/k$n',
        }),
        200,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>['application/json']
        });
  }

  @override
  void close({bool force = false}) {}
}

/// Fake S3: answers 400 for bodies whose length is in [failSizes].
class _FakeS3 implements HttpClientAdapter {
  final Set<int> failSizes = <int>{};
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<int> putSizes = <int>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final int size = (options.data as Uint8List).length;
    putSizes.add(size);
    return ResponseBody.fromString('', failSizes.contains(size) ? 400 : 200);
  }

  @override
  void close({bool force = false}) {}
}

PickedMedia _file(String name, int size, {String mime = 'image/png'}) =>
    PickedMedia(name: name, mimeType: mime, bytes: Uint8List(size));

({MediaUploadBloc bloc, _FakeS3 s3}) _build(MediaKind kind) {
  final _FakeS3 s3 = _FakeS3();
  final MediaUploader uploader = MediaUploader(
    api: ApiClient(
        tokens: _Tokens(),
        baseUrl: 'https://api.test',
        adapter: _FakeApi(),
        logEnabled: false),
    s3: createS3Dio(adapter: s3, logEnabled: false),
  );
  return (
    bloc: MediaUploadBloc(uploader: uploader, kind: kind, caseId: 'c1'),
    s3: s3,
  );
}

void main() {
  final ExploreConfig cfg = ExploreConfig(numRuns: 100);

  // **Validates: Requirements 3.1**
  Glados3(any.letterOrDigits, any.intInRange(0, _mimes.length),
          any.intInRange(-1, 12 * 1024 * 1024), cfg)
      .test('validator returns the same error for any name/type/size',
          (String name, int mimeIdx, int size) {
    final String mime = _mimes[mimeIdx];
    final ImageError? got =
        validateImage(ImageFileInfo(name: name, mimeType: mime, size: size));
    final String? code = _expectedCode(mime, size);
    expect(got, code == null ? isNull : ImageError(name, code));
  });

  test('validator boundaries: 1 byte and 10 MiB ok, 0 and 10 MiB + 1 rejected',
      () {
    ImageError? v(int s) => validateImage(
        ImageFileInfo(name: 'a.png', mimeType: 'image/png', size: s));
    expect(v(1), isNull);
    expect(v(maxImageBytes), isNull);
    expect(v(0), const ImageError('a.png', ValidationCode.fileEmpty));
    expect(v(maxImageBytes + 1),
        const ImageError('a.png', ValidationCode.fileTooLarge));
  });

  // **Validates: Requirements 3.1, 3.2**
  Glados2(any.intInRange(0, 30), any.intInRange(0, 1 << 20), cfg).test(
      'sighting and secondary kinds limit selections to 10 files',
      (int count, int seed) async {
    for (final MediaKind kind in <MediaKind>[
      MediaKind.sighting,
      MediaKind.caseSecondary
    ]) {
      final b = _build(kind);
      b.bloc.add(FilesSelected(<PickedMedia>[
        for (int i = 0; i < count; i++)
          // every 4th file is invalid (wrong type) based on the seed
          (i + seed) % 4 == 0
              ? _file('bad$i.gif', 5, mime: 'image/gif')
              : _file('f$i.png', 1 + i),
      ]));
      await b.bloc.stream.first;
      final int invalid = <int>[
        for (int i = 0; i < count; i++)
          if ((i + seed) % 4 == 0) i
      ].length;
      final int valid = count - invalid;
      final MediaUploadState s = b.bloc.state;
      expect(s.items.length, valid > 10 ? 10 : valid);
      expect(s.errors.length, invalid + (valid > 10 ? valid - 10 : 0));
      expect(
          s.errors.where((e) => e.code == ValidationCode.tooMany).length,
          valid > 10 ? valid - 10 : 0);
      await b.bloc.close();
    }
  });

  // **Validates: Requirements 3.3**
  Glados2(any.intInRange(1, 15), any.intInRange(1, 4), cfg).test(
      'main kind keeps one file and replaces the previous selection',
      (int count, int rounds) async {
    final b = _build(MediaKind.caseMain);
    for (int r = 0; r < rounds; r++) {
      b.bloc.add(FilesSelected(<PickedMedia>[
        for (int i = 0; i < count; i++) _file('r${r}_$i.jpg', 1 + i,
            mime: 'image/jpeg'),
      ]));
      await b.bloc.stream.first;
      expect(b.bloc.state.items.length, 1);
      expect(b.bloc.state.items.single.file.name, 'r${r}_0.jpg');
      expect(b.bloc.state.errors, isEmpty);
    }
    await b.bloc.close();
  });

  // **Validates: Requirements 3.4, 3.8**
  Glados2(any.intInRange(1, 11), any.intInRange(0, 10), cfg).test(
      'failed PUT leaves phase failed; retry skips uploaded files; no Authorization',
      (int n, int failPick) async {
    final int failAt = failPick % n;
    final b = _build(MediaKind.sighting);
    // unique sizes (1..n) identify each file in the fake S3
    b.bloc.add(FilesSelected(<PickedMedia>[
      for (int i = 0; i < n; i++) _file('f$i.png', 1 + i),
    ]));
    await b.bloc.stream.first;
    expect(b.bloc.state.items.length, n);

    b.s3.failSizes.add(1 + failAt);
    b.bloc.add(const UploadStarted());
    await b.bloc.stream.firstWhere((s) => s.phase == MediaPhase.failed);

    MediaUploadState s = b.bloc.state;
    expect(s.failure, isA<Failure>());
    for (int i = 0; i < n; i++) {
      final UploadItemStatus expected = i < failAt
          ? UploadItemStatus.uploaded
          : i == failAt
              ? UploadItemStatus.failed
              : UploadItemStatus.pending;
      expect(s.items[i].status, expected, reason: 'item $i, failAt $failAt');
    }
    // failing file: first attempt + one built-in retry
    expect(b.s3.putSizes.where((x) => x == 1 + failAt).length, 2);

    b.s3.failSizes.clear();
    b.s3.putSizes.clear();
    b.bloc.add(const mb.Retry());
    await b.bloc.stream.firstWhere((s) => s.phase == MediaPhase.done);

    s = b.bloc.state;
    expect(s.items.every((i) => i.status == UploadItemStatus.uploaded), isTrue);
    expect(s.keys.length, n);
    // retry uploads only the files that were not uploaded yet
    expect(b.s3.putSizes, <int>[for (int i = failAt; i < n; i++) 1 + i]);

    // Req 3.8: no Authorization header on any request to S3
    expect(b.s3.requests, isNotEmpty);
    for (final RequestOptions r in b.s3.requests) {
      expect(r.headers.keys.map((String k) => k.toLowerCase()),
          isNot(contains('authorization')));
    }
    await b.bloc.close();
  });

  // **Validates: Requirements 3.8**
  Glados(any.intInRange(1, 2000), cfg).test(
      'S3 Dio PUT carries no Authorization header for any body size',
      (int size) async {
    final _FakeS3 s3 = _FakeS3();
    final Dio dio = createS3Dio(adapter: s3, logEnabled: false);
    await dio.put<dynamic>('https://s3.test/x',
        data: Uint8List(size),
        options: Options(
            contentType: 'image/png',
            headers: <String, dynamic>{'Content-Type': 'image/png'}));
    final RequestOptions r = s3.requests.single;
    expect(r.headers.keys.map((String k) => k.toLowerCase()),
        isNot(contains('authorization')));
    expect(r.headers['Content-Type'], 'image/png');
  });
}

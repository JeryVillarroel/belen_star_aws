import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/log_redactor.dart';
import 'package:belen_star/core/validation/image_validator.dart';

/// What the uploaded file is for.
enum MediaKind {
  /// Main photo of a case (face indexed on confirmation).
  caseMain,

  /// Secondary media of a case (1 to 10 keys per confirmation).
  caseSecondary,

  /// Sighting media (no confirmation call; keys go in the sighting body).
  sighting,
}

/// A file chosen by the user.
class PickedMedia {
  const PickedMedia(
      {required this.name, required this.mimeType, required this.bytes});
  final String name;
  final String mimeType;
  final Uint8List bytes;

  int get size => bytes.length;
  ImageFileInfo get info =>
      ImageFileInfo(name: name, mimeType: mimeType, size: size);
}

/// Thrown before any API call when the file is not valid (Req 12.2).
class MediaValidationException implements Exception {
  const MediaValidationException(this.error);
  final ImageError error;
  @override
  String toString() => 'MediaValidationException($error)';
}

/// Result of `POST .../media-upload-url`.
class PresignedUpload {
  const PresignedUpload({required this.uploadUrl, required this.key});
  final String uploadUrl;
  final String key;
}

/// Uploads images through presigned S3 URLs (Req 12.3 to 12.8).
class MediaUploader {
  MediaUploader({required this.api, required this.s3});

  /// Platform API client (with auth).
  final ApiClient api;

  /// Dedicated Dio without auth (see `createS3Dio`), so `Authorization` is
  /// never sent to S3 (Req 12.8).
  final Dio s3;

  /// Validates [file] and uploads it. Requests a new URL once when the
  /// first attempt fails (Req 12.6). Returns the object key.
  Future<String> upload(
    PickedMedia file,
    MediaKind kind, {
    String? caseId,
    void Function(int percent)? onProgress,
  }) async {
    final ImageError? error = validateImage(file.info);
    if (error != null) throw MediaValidationException(error);
    Object? last;
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        onProgress?.call(0);
        final PresignedUpload p = await requestUrl(file, kind, caseId: caseId);
        await _put(p.uploadUrl, file, onProgress);
        onProgress?.call(100);
        return p.key;
      } on Object catch (e) {
        last = e;
      }
    }
    throw last is Failure ? last : const UnknownFailure();
  }

  /// Requests a presigned URL.
  Future<PresignedUpload> requestUrl(PickedMedia file, MediaKind kind,
      {String? caseId}) async {
    final Response<dynamic> res;
    if (kind == MediaKind.sighting) {
      res = await api.call<dynamic>(ApiRoutes.sightingMediaUploadUrl,
          data: <String, dynamic>{'contentType': file.mimeType});
    } else {
      res = await api.call<dynamic>(
        ApiRoutes.caseMediaUploadUrl,
        pathParams: <String, String>{'caseId': caseId ?? ''},
        data: <String, dynamic>{
          'kind': kind == MediaKind.caseMain ? 'main' : 'secondary',
          'contentType': file.mimeType,
          'size': file.size,
        },
      );
    }
    final Object? d = res.data;
    if (d is Map && d['uploadUrl'] is String && d['key'] is String) {
      return PresignedUpload(
          uploadUrl: d['uploadUrl'] as String, key: d['key'] as String);
    }
    throw const UnknownFailure();
  }

  Future<void> _put(String url, PickedMedia file,
      void Function(int percent)? onProgress) async {
    try {
      await s3.put<dynamic>(
        url,
        data: file.bytes,
        options: Options(
          contentType: file.mimeType,
          headers: <String, dynamic>{'Content-Type': file.mimeType},
        ),
        onSendProgress: (int sent, int total) =>
            onProgress?.call(progressPercent(sent, total)),
      );
    } on DioException catch (e) {
      final Object? f = e.error;
      final int? status = e.response?.statusCode;
      // Redacted: only the step and the HTTP status, never the presigned URL.
      if (kDebugMode) {
        debugPrint(redact('media upload: S3 PUT failed (status: $status)'));
      }
      throw f is Failure ? f : UnknownFailure(status: status);
    }
  }

  /// Confirms uploaded keys for a case: one main key or 1 to 10 secondary
  /// keys (Req 12.4, 12.10). An indexing failure surfaces as a [Failure]
  /// with status 422 (see [isNoFaceFailure]).
  Future<void> confirm(String caseId, MediaKind kind, List<String> keys) async {
    if (kind == MediaKind.sighting) {
      throw ArgumentError('Sighting media has no confirmation call');
    }
    if (kind == MediaKind.caseMain) {
      if (keys.length != 1) throw ArgumentError('Exactly one main key');
    } else if (keys.isEmpty || keys.length > maxSecondaryFiles) {
      throw ArgumentError('1 to $maxSecondaryFiles secondary keys');
    }
    await api.call<dynamic>(
      ApiRoutes.confirmCaseMedia,
      pathParams: <String, String>{'caseId': caseId},
      data: kind == MediaKind.caseMain
          ? <String, dynamic>{'kind': 'main', 'key': keys.first}
          : <String, dynamic>{'kind': 'secondary', 'keys': keys},
    );
  }
  /// Saved photos of a case with signed URLs (`GET /cases/{caseId}/media`).
  Future<CaseMediaList> listCaseMedia(String caseId) async {
    final Response<dynamic> res = await api.call<dynamic>(
      ApiRoutes.listCaseMedia,
      pathParams: <String, String>{'caseId': caseId},
    );
    return CaseMediaList.fromJson(res.data);
  }
  /// Deletes one saved photo by its object key.
  Future<void> deleteCaseMedia(String caseId, String key) async {
    await api.call<dynamic>(
      ApiRoutes.deleteCaseMedia,
      pathParams: <String, String>{'caseId': caseId},
      query: <String, dynamic>{'key': key},
    );
  }
}

/// One saved photo of a case: S3 key plus a signed, temporary URL.
class CaseMediaItem {
  const CaseMediaItem({required this.key, required this.url});
  final String key;
  final String url;
  static CaseMediaItem? tryFromJson(Object? json) {
    if (json is Map && json['key'] is String && json['url'] is String) {
      return CaseMediaItem(key: json['key'] as String, url: json['url'] as String);
    }
    return null;
  }
}
/// Result of `GET /cases/{caseId}/media`.
class CaseMediaList {
  const CaseMediaList({this.main, this.secondary = const <CaseMediaItem>[]});
  final CaseMediaItem? main;
  final List<CaseMediaItem> secondary;
  factory CaseMediaList.fromJson(Object? json) {
    final Map<dynamic, dynamic> m = json is Map ? json : const <String, dynamic>{};
    final Object? raw = m['secondary'];
    return CaseMediaList(
      main: CaseMediaItem.tryFromJson(m['main']),
      secondary: <CaseMediaItem>[
        if (raw is List)
          for (final Object? r in raw) ?CaseMediaItem.tryFromJson(r),
      ],
    );
  }
}
/// Integer percentage of [sent] out of [total], clamped to 0..100.
/// Unknown totals (<= 0) give 0. Monotonic in [sent] (Req 12.5).
int progressPercent(int sent, int total) {
  if (total <= 0 || sent <= 0) return 0;
  if (sent >= total) return 100;
  return (sent * 100) ~/ total;
}

/// True when confirming the main photo failed because no face was found
/// (API answers 422) (Req 12.7).
bool isNoFaceFailure(Object? failure) =>
    failure is Failure && failure.status == 422;

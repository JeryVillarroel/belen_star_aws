import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/image_validator.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';

sealed class MediaUploadEvent extends Equatable {
  const MediaUploadEvent();
  @override
  List<Object?> get props => <Object?>[];
}

/// The user chose files. Invalid files are reported and not added.
final class FilesSelected extends MediaUploadEvent {
  const FilesSelected(this.files);
  final List<PickedMedia> files;
  @override
  List<Object?> get props => <Object?>[files];
}

/// The user pressed upload.
final class UploadStarted extends MediaUploadEvent {
  const UploadStarted();
}

/// The user pressed retry after a failure.
final class Retry extends MediaUploadEvent {
  const Retry();
}

enum UploadItemStatus { pending, uploading, uploaded, failed }

class UploadItem extends Equatable {
  const UploadItem({
    required this.file,
    this.percent = 0,
    this.status = UploadItemStatus.pending,
    this.key,
  });
  final PickedMedia file;
  final int percent;
  final UploadItemStatus status;
  final String? key;

  UploadItem copyWith(
          {int? percent, UploadItemStatus? status, String? key}) =>
      UploadItem(
        file: file,
        percent: percent ?? this.percent,
        status: status ?? this.status,
        key: key ?? this.key,
      );

  @override
  List<Object?> get props =>
      <Object?>[file.name, file.size, percent, status, key];
}

enum MediaPhase { idle, uploading, confirming, done, failed }

class MediaUploadState extends Equatable {
  const MediaUploadState({
    this.items = const <UploadItem>[],
    this.errors = const <ImageError>[],
    this.phase = MediaPhase.idle,
    this.noFaceDetected = false,
    this.failure,
  });
  final List<UploadItem> items;

  /// One error per rejected file; the UI names the file (Req 12.2).
  final List<ImageError> errors;
  final MediaPhase phase;

  /// Main photo had no detectable face (Req 12.7).
  final bool noFaceDetected;
  final Failure? failure;

  /// Keys of the uploaded files (for sightings).
  List<String> get keys =>
      items.map((i) => i.key).whereType<String>().toList();

  MediaUploadState copyWith({
    List<UploadItem>? items,
    List<ImageError>? errors,
    MediaPhase? phase,
    bool? noFaceDetected,
    Failure? failure,
    bool clearFailure = false,
  }) =>
      MediaUploadState(
        items: items ?? this.items,
        errors: errors ?? this.errors,
        phase: phase ?? this.phase,
        noFaceDetected: noFaceDetected ?? this.noFaceDetected,
        failure: clearFailure ? null : (failure ?? this.failure),
      );

  @override
  List<Object?> get props =>
      <Object?>[items, errors, phase, noFaceDetected, failure];
}

/// Selection, upload and confirmation of media for a case or a sighting.
class MediaUploadBloc extends Bloc<MediaUploadEvent, MediaUploadState> {
  MediaUploadBloc({
    required this.uploader,
    required this.kind,
    this.caseId,
  }) : super(const MediaUploadState()) {
    on<FilesSelected>(_onSelected);
    on<UploadStarted>((e, emit) => _run(emit));
    on<Retry>((e, emit) => _run(emit));
  }

  final MediaUploader uploader;
  final MediaKind kind;
  final String? caseId;

  void _onSelected(FilesSelected e, Emitter<MediaUploadState> emit) {
    final List<ImageError> errors = <ImageError>[];
    final List<UploadItem> items =
        kind == MediaKind.caseMain ? <UploadItem>[] : [...state.items];
    final List<PickedMedia> candidates =
        kind == MediaKind.caseMain && e.files.isNotEmpty
            ? <PickedMedia>[e.files.first]
            : e.files;
    for (final PickedMedia f in candidates) {
      final ImageError? err = validateImage(f.info);
      if (err != null) {
        errors.add(err);
      } else if (items.length >= maxSecondaryFiles &&
          kind != MediaKind.caseMain) {
        errors.add(ImageError(f.name, ValidationCode.tooMany));
      } else {
        items.add(UploadItem(file: f));
      }
    }
    emit(MediaUploadState(items: items, errors: errors));
  }

  Future<void> _run(Emitter<MediaUploadState> emit) async {
    if (state.items.isEmpty || state.phase == MediaPhase.uploading) return;
    emit(state.copyWith(
        phase: MediaPhase.uploading,
        noFaceDetected: false,
        clearFailure: true,
        errors: const <ImageError>[]));
    final List<UploadItem> items = [...state.items];
    for (int i = 0; i < items.length; i++) {
      if (items[i].status == UploadItemStatus.uploaded) continue;
      items[i] =
          items[i].copyWith(status: UploadItemStatus.uploading, percent: 0);
      emit(state.copyWith(items: [...items]));
      try {
        final String key = await uploader.upload(
          items[i].file,
          kind,
          caseId: caseId,
          onProgress: (int p) {
            items[i] = items[i].copyWith(percent: p);
            emit(state.copyWith(items: [...items]));
          },
        );
        items[i] = items[i]
            .copyWith(status: UploadItemStatus.uploaded, percent: 100, key: key);
        emit(state.copyWith(items: [...items]));
      } on Object catch (err) {
        items[i] = items[i].copyWith(status: UploadItemStatus.failed);
        emit(state.copyWith(
          items: [...items],
          phase: MediaPhase.failed,
          failure: err is Failure ? err : const UnknownFailure(),
        ));
        return;
      }
    }
    if (kind == MediaKind.sighting) {
      emit(state.copyWith(items: [...items], phase: MediaPhase.done));
      return;
    }
    emit(state.copyWith(items: [...items], phase: MediaPhase.confirming));
    try {
      await uploader.confirm(caseId ?? '', kind,
          items.map((i) => i.key!).toList());
      emit(state.copyWith(phase: MediaPhase.done));
    } on Object catch (err) {
      final bool noFace = kind == MediaKind.caseMain && isNoFaceFailure(err);
      emit(state.copyWith(
        phase: MediaPhase.failed,
        noFaceDetected: noFace,
        failure: err is Failure ? err : const UnknownFailure(),
      ));
    }
  }
}

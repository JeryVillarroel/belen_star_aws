import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';

enum GalleryPhase { loading, ready, error }

class CaseMediaGalleryState extends Equatable {
  const CaseMediaGalleryState({
    this.phase = GalleryPhase.loading,
    this.media = const CaseMediaList(),
    this.deleting = const <String>{},
    this.deleteFailed = false,
  });
  final GalleryPhase phase;
  final CaseMediaList media;
  /// Keys whose delete request is in flight.
  final Set<String> deleting;
  /// True after the last delete failed; cleared by the next action.
  final bool deleteFailed;

  CaseMediaGalleryState copyWith({
    GalleryPhase? phase,
    CaseMediaList? media,
    Set<String>? deleting,
    bool? deleteFailed,
  }) =>
      CaseMediaGalleryState(
        phase: phase ?? this.phase,
        media: media ?? this.media,
        deleting: deleting ?? this.deleting,
        deleteFailed: deleteFailed ?? this.deleteFailed,
      );

  @override
  List<Object?> get props => <Object?>[
        phase,
        media.main?.key,
        media.secondary.map((CaseMediaItem i) => i.key).toList(),
        deleting,
        deleteFailed,
      ];
}

/// Saved photos of a case: loads them and deletes one at a time.
class CaseMediaGalleryCubit extends Cubit<CaseMediaGalleryState> {
  CaseMediaGalleryCubit({required this.uploader, required this.caseId})
      : super(const CaseMediaGalleryState());
  final MediaUploader uploader;
  final String caseId;

  Future<void> load() async {
    emit(state.copyWith(phase: GalleryPhase.loading, deleteFailed: false));
    try {
      final CaseMediaList media = await uploader.listCaseMedia(caseId);
      emit(state.copyWith(phase: GalleryPhase.ready, media: media));
    } on Object {
      emit(state.copyWith(phase: GalleryPhase.error));
    }
  }

  Future<void> delete(String key) async {
    if (state.deleting.contains(key)) return;
    emit(state.copyWith(
        deleting: <String>{...state.deleting, key}, deleteFailed: false));
    try {
      await uploader.deleteCaseMedia(caseId, key);
      final CaseMediaList m = state.media;
      emit(state.copyWith(
        media: CaseMediaList(
          main: m.main?.key == key ? null : m.main,
          secondary: m.secondary.where((CaseMediaItem i) => i.key != key).toList(),
        ),
        deleting: <String>{...state.deleting}..remove(key),
      ));
    } on Object {
      emit(state.copyWith(
        deleting: <String>{...state.deleting}..remove(key),
        deleteFailed: true,
      ));
    }
  }
}

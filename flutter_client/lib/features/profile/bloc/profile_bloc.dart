import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';

// ---------------------------------------------------------------------------
// Pure helpers
// ---------------------------------------------------------------------------

Map<String, dynamic> _editable(UserProfile p) => <String, dynamic>{
      'fullName': p.fullName,
      'phone': p.phone,
      'country': p.country,
      'document': p.document,
    };

/// Changed editable fields between [profile] and the [edited] form values
/// (Req 7.2). Text is trimmed; a blank document is "no document", so it is
/// not a change when the profile has none.
Map<String, dynamic> changedProfileFields(
    UserProfile profile, Map<String, dynamic> edited) {
  String? text(Object? v) => v is String ? v.trim() : null;
  final normalized = <String, dynamic>{
    'fullName': text(edited['fullName']) ?? profile.fullName,
    'phone': text(edited['phone']) ?? profile.phone,
    'country': text(edited['country']) ?? profile.country,
    'document': edited.containsKey('document')
        ? _normalizeDocument(text(edited['document']), profile.document)
        : profile.document,
  };
  return profileDiffPayload(_editable(profile), normalized);
}

Object? _normalizeDocument(String? edited, String? original) {
  if (edited == null || edited.isEmpty) {
    final hadDocument = original != null && original.isNotEmpty;
    return hadDocument ? '' : original;
  }
  return edited;
}

/// True when [changes] contains a new phone (Req 7.4: warn before saving).
bool changesPhone(Map<String, dynamic> changes) =>
    changes.containsKey('phone');

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class ProfileEvent extends Equatable {
  const ProfileEvent();
  @override
  List<Object?> get props => const [];
}

/// Shows the profile. With [profile] (already read on session start) no
/// request is made; otherwise `GET /users/me` is called (Req 6.1).
class ProfileLoaded extends ProfileEvent {
  const ProfileLoaded({this.profile});
  final UserProfile? profile;
  @override
  List<Object?> get props => [profile];
}

/// Saves the edited form values (`fullName`, `phone`, `country`, `document`).
/// Only the fields that differ from the loaded profile are sent (Req 7.2).
class ProfileSaved extends ProfileEvent {
  const ProfileSaved(this.edited);
  final Map<String, dynamic> edited;
  @override
  List<Object?> get props => [edited];
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

enum ProfileStatus { initial, loading, ready, saving }

class ProfileState extends Equatable {
  const ProfileState({
    this.status = ProfileStatus.initial,
    this.profile,
    this.fieldErrors = const {},
    this.failure,
    this.saveCount = 0,
    this.navigateToOnboarding = false,
  });

  final ProfileStatus status;
  final UserProfile? profile;

  /// Field name to validation code or API message (Req 7.3, 4.5).
  final Map<String, String> fieldErrors;
  final Failure? failure;

  /// Incremented after each successful save so the UI can show a confirmation.
  final int saveCount;

  /// The saved profile is not WhatsApp-verified: go to /onboarding (Req 7.5).
  final bool navigateToOnboarding;

  bool get busy =>
      status == ProfileStatus.loading || status == ProfileStatus.saving;

  /// The phone belongs to another user; previous values were kept (Req 7.6).
  bool get phoneTaken => failure is PhoneAlreadyVerifiedFailure;

  @override
  List<Object?> get props =>
      [status, profile, fieldErrors, failure, saveCount, navigateToOnboarding];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  ProfileBloc({required UsersRepository repository, UserProfile? initialProfile})
      : _repo = repository,
        super(ProfileState(
          status:
              initialProfile == null ? ProfileStatus.initial : ProfileStatus.ready,
          profile: initialProfile,
        )) {
    on<ProfileLoaded>(_onLoaded);
    on<ProfileSaved>(_onSaved);
  }

  final UsersRepository _repo;

  Future<void> _onLoaded(ProfileLoaded e, Emitter<ProfileState> emit) async {
    if (e.profile != null) {
      emit(ProfileState(status: ProfileStatus.ready, profile: e.profile));
      return;
    }
    emit(ProfileState(status: ProfileStatus.loading, profile: state.profile));
    try {
      final p = await _repo.getMe();
      emit(ProfileState(status: ProfileStatus.ready, profile: p));
    } on Failure catch (f) {
      emit(ProfileState(
          status: ProfileStatus.ready, profile: state.profile, failure: f));
    }
  }

  Future<void> _onSaved(ProfileSaved e, Emitter<ProfileState> emit) async {
    final current = state.profile;
    if (current == null || state.busy) return;
    final changes = changedProfileFields(current, e.edited);
    if (changes.isEmpty) {
      emit(ProfileState(status: ProfileStatus.ready, profile: current));
      return;
    }
    // Req 7.3: validate only the changed fields; no API call when invalid.
    final errors = validateProfileEdit(
      fullName: changes['fullName'] as String?,
      phone: changes['phone'] as String?,
      country: changes['country'] as String?,
      document: changes['document'] as String?,
    );
    if (errors.isNotEmpty) {
      emit(ProfileState(
          status: ProfileStatus.ready, profile: current, fieldErrors: errors));
      return;
    }
    emit(ProfileState(status: ProfileStatus.saving, profile: current));
    try {
      final updated = _merge(current, await _repo.updateMe(changes), changes);
      emit(ProfileState(
        status: ProfileStatus.ready,
        profile: updated,
        saveCount: state.saveCount + 1,
        navigateToOnboarding: !updated.whatsappVerified,
      ));
    } on ValidationFailure catch (f) {
      emit(ProfileState(
        status: ProfileStatus.ready,
        profile: current,
        failure: f,
        fieldErrors: f.fieldErrors,
      ));
    } on Failure catch (f) {
      // Includes 409 PHONE_ALREADY_VERIFIED: previous values are kept (Req 7.6).
      emit(ProfileState(
          status: ProfileStatus.ready, profile: current, failure: f));
    }
  }

  /// The API response may omit `document`; keep the sent or previous value.
  UserProfile _merge(UserProfile previous, UserProfile response,
      Map<String, dynamic> sent) {
    if (response.document != null) return response;
    final sentDoc = sent.containsKey('document')
        ? (sent['document'] as String?)
        : previous.document;
    return UserProfile(
      userSub: response.userSub.isEmpty ? previous.userSub : response.userSub,
      fullName: response.fullName,
      email: response.email,
      phone: response.phone,
      country: response.country,
      profile: response.profile,
      status: response.status,
      whatsappVerified: response.whatsappVerified,
      document: (sentDoc == null || sentDoc.isEmpty) ? null : sentDoc,
    );
  }
}

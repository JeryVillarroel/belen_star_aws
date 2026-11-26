import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/sighting_validator.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';

/// Reporter data prefilled from the User_Profile (Req 13.2).
ReporterInfo reporterPrefill(UserProfile? profile) => profile == null
    ? const ReporterInfo()
    : ReporterInfo(
        email: profile.email,
        phone: profile.phone,
        name: profile.fullName.isEmpty ? null : profile.fullName);

/// Parses a coordinate typed by the user; accepts a decimal comma.
double? parseCoordinate(String? text) {
  final String t = (text ?? '').trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final double? v = double.tryParse(t);
  return v != null && v.isFinite ? v : null;
}

/// Parses an optional sighting time (`2025-01-31 14:05` or ISO 8601).
DateTime? parseSeenAt(String? text) {
  final String t = (text ?? '').trim();
  if (t.isEmpty) return null;
  return DateTime.tryParse(t.replaceFirst(' ', 'T'));
}

sealed class SightingFormEvent extends Equatable {
  const SightingFormEvent();
  @override
  List<Object?> get props => const <Object?>[];
}

/// The set of uploaded media keys changed (Req 13.4). The list replaces the
/// previous one; duplicates are dropped.
final class MediaAdded extends SightingFormEvent {
  const MediaAdded(this.keys);
  final List<String> keys;
  @override
  List<Object?> get props => <Object?>[keys];
}

/// The user pressed submit with the raw field texts.
final class Submitted extends SightingFormEvent {
  const Submitted({
    this.lat = '',
    this.lon = '',
    this.address = '',
    this.description = '',
    this.seenAt = '',
    this.reporterEmail = '',
    this.reporterPhone = '',
    this.reporterName = '',
  });

  final String lat;
  final String lon;
  final String address;
  final String description;
  final String seenAt;
  final String reporterEmail;
  final String reporterPhone;
  final String reporterName;

  @override
  List<Object?> get props => <Object?>[
        lat,
        lon,
        address,
        description,
        seenAt,
        reporterEmail,
        reporterPhone,
        reporterName,
      ];
}

enum SightingFormStatus { editing, submitting, success, failure }

class SightingFormState extends Equatable {
  const SightingFormState({
    this.status = SightingFormStatus.editing,
    this.mediaKeys = const <String>[],
    this.fieldErrors = const <String, String>{},
    this.sightingId,
    this.failure,
  });

  final SightingFormStatus status;
  final List<String> mediaKeys;

  /// Field key (see `validateSighting`) to validation code.
  final FieldErrors fieldErrors;

  /// Id shown in the confirmation (Req 13.5).
  final String? sightingId;
  final Failure? failure;

  SightingFormState copyWith({
    SightingFormStatus? status,
    List<String>? mediaKeys,
    FieldErrors? fieldErrors,
    String? sightingId,
    Failure? failure,
    bool clearFailure = false,
  }) =>
      SightingFormState(
        status: status ?? this.status,
        mediaKeys: mediaKeys ?? this.mediaKeys,
        fieldErrors: fieldErrors ?? this.fieldErrors,
        sightingId: sightingId ?? this.sightingId,
        failure: clearFailure ? null : (failure ?? this.failure),
      );

  @override
  List<Object?> get props =>
      <Object?>[status, mediaKeys, fieldErrors, sightingId, failure];
}

/// Validates and submits a sighting for one case (Req 13.1 to 13.6).
class SightingFormBloc extends Bloc<SightingFormEvent, SightingFormState> {
  SightingFormBloc({
    required this.repository,
    required this.caseId,
    this.profile,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        super(const SightingFormState()) {
    on<MediaAdded>(_onMediaAdded);
    on<Submitted>(_onSubmitted);
  }

  final SightingsRepository repository;
  final String caseId;
  final UserProfile? profile;
  final DateTime Function() _clock;

  /// Values to prefill reporter fields with (Req 13.2).
  ReporterInfo get prefill => reporterPrefill(profile);

  void _onMediaAdded(MediaAdded e, Emitter<SightingFormState> emit) {
    final List<String> keys = e.keys.toSet().toList();
    final FieldErrors errors = <String, String>{...state.fieldErrors};
    if (keys.isNotEmpty && keys.length <= 10) errors.remove('media');
    emit(state.copyWith(mediaKeys: keys, fieldErrors: errors));
  }

  Future<void> _onSubmitted(
      Submitted e, Emitter<SightingFormState> emit) async {
    if (state.status == SightingFormStatus.submitting) return;
    final double? lat = parseCoordinate(e.lat);
    final double? lon = parseCoordinate(e.lon);
    final DateTime? seenAt = parseSeenAt(e.seenAt);
    String? opt(String s) => s.trim().isEmpty ? null : s.trim();

    final FieldErrors errors = validateSighting(
      SightingFormInput(
        lat: lat,
        lon: lon,
        address: opt(e.address),
        description: e.description.trim(),
        seenAt: seenAt,
        reporterEmail: e.reporterEmail.trim(),
        reporterPhone: e.reporterPhone.trim(),
        reporterName: opt(e.reporterName),
        mediaCount: state.mediaKeys.length,
      ),
      now: _clock(),
    );
    // Typed text that is not a number or date is a format error.
    if (e.lat.trim().isNotEmpty && lat == null) {
      errors['lat'] = ValidationCode.invalidFormat;
    }
    if (e.lon.trim().isNotEmpty && lon == null) {
      errors['lon'] = ValidationCode.invalidFormat;
    }
    if (e.seenAt.trim().isNotEmpty && seenAt == null) {
      errors['seenAt'] = ValidationCode.invalidFormat;
    }
    if (errors.isNotEmpty) {
      emit(state.copyWith(
          status: SightingFormStatus.editing,
          fieldErrors: errors,
          clearFailure: true));
      return;
    }

    emit(state.copyWith(
        status: SightingFormStatus.submitting,
        fieldErrors: const <String, String>{},
        clearFailure: true));
    try {
      final String id = await repository.create(
        caseId,
        SightingSubmission(
          lat: lat!,
          lon: lon!,
          address: opt(e.address),
          description: e.description.trim(),
          seenAt: seenAt,
          reporterEmail: e.reporterEmail.trim(),
          reporterPhone: e.reporterPhone.trim(),
          reporterName: opt(e.reporterName),
          mediaKeys: state.mediaKeys,
        ),
      );
      emit(state.copyWith(status: SightingFormStatus.success, sightingId: id));
    } on ValidationFailure catch (f) {
      emit(state.copyWith(
        status: SightingFormStatus.failure,
        failure: f,
        fieldErrors: <String, String>{
          for (final MapEntry<String, String> en in f.fieldErrors.entries)
            en.key: ValidationCode.invalidFormat,
        },
      ));
    } on Failure catch (f) {
      emit(state.copyWith(status: SightingFormStatus.failure, failure: f));
    } on Object {
      emit(state.copyWith(
          status: SightingFormStatus.failure, failure: const UnknownFailure()));
    }
  }
}

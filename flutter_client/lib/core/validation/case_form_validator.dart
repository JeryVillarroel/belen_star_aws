import 'validators.dart';

/// Allowed police report statuses.
const List<String> policeReportStatuses = [
  'NO_REPORTADO',
  'EN_TRAMITE',
  'REGISTRADO',
];

/// Maximum minutes a last-seen time may be in the future.
const int maxFutureMinutes = 5;

/// Case form values (create and edit share the same validator).
class CaseFormInput {
  const CaseFormInput({
    this.fullName,
    this.nicknames,
    this.age,
    this.birthDate,
    this.gender,
    this.nationality,
    this.languages,
    this.heightCm,
    this.build,
    this.hair,
    this.facialFeatures,
    this.skinTone,
    this.distinguishingMarks,
    this.lastSeenAt,
    this.lat,
    this.lon,
    this.address,
    this.clothing,
    this.circumstances,
    this.urgentMedication = false,
    this.medicationDetails,
    this.physicalDisabilities,
    this.cognitiveConditions,
    this.notes,
    this.policeReportStatus,
    this.officialCaseNumber,
    this.contactFullName,
    this.contactPhone,
    this.contactEmail,
  });

  final String? fullName;
  final List<String>? nicknames;
  final int? age;
  final String? birthDate;
  final String? gender;
  final String? nationality;
  final List<String>? languages;
  final int? heightCm;
  final String? build;
  final String? hair;
  final String? facialFeatures;
  final String? skinTone;
  final String? distinguishingMarks;
  final DateTime? lastSeenAt;
  final double? lat;
  final double? lon;
  final String? address;
  final String? clothing;
  final String? circumstances;
  final bool urgentMedication;
  final String? medicationDetails;
  final String? physicalDisabilities;
  final String? cognitiveConditions;
  final String? notes;
  final String? policeReportStatus;
  final String? officialCaseNumber;
  final String? contactFullName;
  final String? contactPhone;
  final String? contactEmail;
}

/// Validates a case form and reports every violating field.
/// Required: fullName, age, gender, lastSeenAt, lat, lon, address, clothing
/// and the contact (name, phone, email). Field keys match [CaseFormInput].
FieldErrors validateCaseForm(CaseFormInput v, {required DateTime now}) {
  final errors = <String, String>{};
  void put(String field, String? code) {
    if (code != null) errors[field] = code;
  }

  put('fullName', validateRequiredText(v.fullName, max: 200));
  put(
    'nicknames',
    validateStringList(v.nicknames, maxItems: 10, maxItemLength: 100),
  );
  put('age', validateIntRange(v.age, min: 0, max: 120, required: true));
  put('birthDate', validateOptionalText(v.birthDate, max: 50));
  put('gender', validateRequiredText(v.gender, max: 100));
  put('nationality', _optionalRequiredLen(v.nationality, 100));
  put(
    'languages',
    validateStringList(v.languages, maxItems: 10, maxItemLength: 50),
  );
  put('heightCm', validateIntRange(v.heightCm, min: 20, max: 260));
  put('build', validateOptionalText(v.build, max: 500));
  put('hair', validateOptionalText(v.hair, max: 500));
  put('facialFeatures', validateOptionalText(v.facialFeatures, max: 500));
  put('skinTone', validateOptionalText(v.skinTone, max: 500));
  put(
    'distinguishingMarks',
    validateOptionalText(v.distinguishingMarks, max: 500),
  );

  if (v.lastSeenAt == null) {
    errors['lastSeenAt'] = ValidationCode.required;
  } else if (v.lastSeenAt!.isAfter(
    now.add(const Duration(minutes: maxFutureMinutes)),
  )) {
    errors['lastSeenAt'] = ValidationCode.inFuture;
  }
  put('lat', validateLatitude(v.lat));
  put('lon', validateLongitude(v.lon));
  put('address', validateRequiredText(v.address, max: 500));
  put('clothing', validateRequiredText(v.clothing, max: 1000));
  put('circumstances', validateOptionalText(v.circumstances, max: 2000));
  put(
    'medicationDetails',
    validateOptionalText(v.medicationDetails, max: 1000),
  );
  put(
    'physicalDisabilities',
    validateOptionalText(v.physicalDisabilities, max: 1000),
  );
  put(
    'cognitiveConditions',
    validateOptionalText(v.cognitiveConditions, max: 1000),
  );
  put('notes', validateOptionalText(v.notes, max: 2000));

  final ps = v.policeReportStatus;
  if (ps != null && ps.isNotEmpty && !policeReportStatuses.contains(ps)) {
    errors['policeReportStatus'] = ValidationCode.invalidFormat;
  }
  put(
    'officialCaseNumber',
    validateOptionalText(v.officialCaseNumber, max: 50),
  );

  put('contactFullName', validateRequiredText(v.contactFullName, max: 200));
  put('contactPhone', validateE164(v.contactPhone));
  put('contactEmail', validateEmail(v.contactEmail));
  return errors;
}

/// Nationality: optional, but when provided it must be 1 to 100 characters.
String? _optionalRequiredLen(String? value, int max) {
  if (value == null || value.trim().isEmpty) return null;
  return validateRequiredText(value, max: max);
}

/// Status-change note: 0 to 1000 characters.
String? validateStatusNote(String? note) =>
    validateOptionalText(note, max: 1000);

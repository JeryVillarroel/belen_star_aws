import 'validators.dart';

/// Sighting form values.
class SightingFormInput {
  const SightingFormInput({
    this.lat,
    this.lon,
    this.address,
    this.description,
    this.seenAt,
    this.reporterEmail,
    this.reporterPhone,
    this.reporterName,
    this.mediaCount = 0,
  });

  final double? lat;
  final double? lon;
  final String? address;
  final String? description;
  final DateTime? seenAt;
  final String? reporterEmail;
  final String? reporterPhone;
  final String? reporterName;
  final int mediaCount;
}

/// Validates a sighting and reports every violating field.
/// Field keys: lat, lon, address, description, seenAt, reporterEmail,
/// reporterPhone, reporterName, media.
FieldErrors validateSighting(SightingFormInput v, {required DateTime now}) {
  final errors = <String, String>{};
  void put(String field, String? code) {
    if (code != null) errors[field] = code;
  }

  put('lat', validateLatitude(v.lat));
  put('lon', validateLongitude(v.lon));
  put('address', validateOptionalText(v.address, max: 300));
  put('description', validateRequiredText(v.description, min: 5, max: 3000));
  if (v.seenAt != null && v.seenAt!.isAfter(now)) {
    errors['seenAt'] = ValidationCode.inFuture;
  }
  put('reporterEmail', validateEmail(v.reporterEmail));
  put('reporterPhone', validateE164(v.reporterPhone));
  put('reporterName', validateOptionalText(v.reporterName, max: 100));
  if (v.mediaCount < 1) {
    errors['media'] = ValidationCode.required;
  } else if (v.mediaCount > 10) {
    errors['media'] = ValidationCode.tooMany;
  }
  return errors;
}

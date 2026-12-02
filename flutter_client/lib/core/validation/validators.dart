/// Pure field validators shared by the registration, profile, case, sighting
/// and admin forms. Each validator returns `null` when the value is valid or a
/// stable error code (see [ValidationCode]) that the UI maps to a localized
/// message. No validator throws.
library;

/// Stable error codes returned by the validators.
abstract final class ValidationCode {
  static const required = 'required';
  static const tooLong = 'tooLong';
  static const tooShort = 'tooShort';
  static const invalidFormat = 'invalidFormat';
  static const outOfRange = 'outOfRange';
  static const inFuture = 'inFuture';
  static const tooMany = 'tooMany';
  static const itemInvalid = 'itemInvalid';
  static const invalidType = 'invalidType';
  static const fileEmpty = 'fileEmpty';
  static const fileTooLarge = 'fileTooLarge';
  static const rangeOrder = 'rangeOrder';
  static const rangeTooLong = 'rangeTooLong';
}

/// Map of field name to error code. Empty means the form is valid.
typedef FieldErrors = Map<String, String>;

final RegExp _e164 = RegExp(r'^\+[1-9][0-9]{7,14}$');
final RegExp _country = RegExp(r'^[A-Z]{2}$');
final RegExp _code6 = RegExp(r'^[0-9]{6}$');
final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Number of characters (Unicode code points) of [s].
int charLength(String s) => s.runes.length;

/// `+` followed by 8 to 15 digits, first digit 1 to 9. ASCII digits only.
bool isValidE164(String? value) => value != null && _e164.hasMatch(value);

/// Two uppercase ASCII letters.
bool isValidCountry(String? value) => value != null && _country.hasMatch(value);

/// Exactly 6 ASCII digits.
bool isValidVerificationCode(String? value) =>
    value != null && _code6.hasMatch(value);

String? validateE164(String? value) {
  if (value == null || value.isEmpty) return ValidationCode.required;
  return isValidE164(value) ? null : ValidationCode.invalidFormat;
}

String? validateCountry(String? value) {
  if (value == null || value.isEmpty) return ValidationCode.required;
  return isValidCountry(value) ? null : ValidationCode.invalidFormat;
}

String? validateVerificationCode(String? value) {
  if (value == null || value.isEmpty) return ValidationCode.required;
  return isValidVerificationCode(value) ? null : ValidationCode.invalidFormat;
}

/// Required text of [min]..[max] characters. A value that is blank after
/// trimming counts as missing, and length is measured on the trimmed value.
String? validateRequiredText(String? value, {int min = 1, required int max}) {
  final t = value?.trim() ?? '';
  if (t.isEmpty) return ValidationCode.required;
  final n = charLength(t);
  if (n < min) return ValidationCode.tooShort;
  if (n > max) return ValidationCode.tooLong;
  return null;
}

/// Optional text of 0..[max] characters (null and empty are valid).
String? validateOptionalText(String? value, {required int max}) {
  if (value == null) return null;
  return charLength(value.trim()) > max ? ValidationCode.tooLong : null;
}

/// Full name, 1 to 200 characters.
String? validateFullName(String? value) =>
    validateRequiredText(value, max: 200);

/// Required email, valid shape, up to 254 characters.
String? validateEmail(String? value) {
  final t = value?.trim() ?? '';
  if (t.isEmpty) return ValidationCode.required;
  if (charLength(t) > 254) return ValidationCode.tooLong;
  return _email.hasMatch(t) ? null : ValidationCode.invalidFormat;
}

/// Optional document, 0 to 50 characters.
String? validateDocument(String? value) => validateOptionalText(value, max: 50);

/// Registration profile choices.
const List<String> registrationProfiles = ['Denunciante', 'Reportador'];

String? validateProfileChoice(String? value) {
  if (value == null || value.isEmpty) return ValidationCode.required;
  return registrationProfiles.contains(value)
      ? null
      : ValidationCode.invalidFormat;
}

/// Optional integer within [min]..[max]. Null is valid when not [required].
String? validateIntRange(
  int? value, {
  required int min,
  required int max,
  bool required = false,
}) {
  if (value == null) return required ? ValidationCode.required : null;
  return value < min || value > max ? ValidationCode.outOfRange : null;
}

/// Optional/required coordinate within [min]..[max]; rejects NaN and infinity.
String? validateCoordinate(
  double? value, {
  required double min,
  required double max,
  bool required = true,
}) {
  if (value == null) return required ? ValidationCode.required : null;
  if (value.isNaN || value.isInfinite) return ValidationCode.invalidFormat;
  return value < min || value > max ? ValidationCode.outOfRange : null;
}

String? validateLatitude(double? value, {bool required = true}) =>
    validateCoordinate(value, min: -90, max: 90, required: required);

String? validateLongitude(double? value, {bool required = true}) =>
    validateCoordinate(value, min: -180, max: 180, required: required);

/// List of 0..[maxItems] entries, each of 1..[maxItemLength] characters.
String? validateStringList(
  List<String>? values, {
  required int maxItems,
  required int maxItemLength,
}) {
  if (values == null) return null;
  if (values.length > maxItems) return ValidationCode.tooMany;
  for (final v in values) {
    final n = charLength(v.trim());
    if (n < 1 || n > maxItemLength) return ValidationCode.itemInvalid;
  }
  return null;
}

/// Registration form values.
class RegistrationInput {
  const RegistrationInput({
    this.fullName,
    this.email,
    this.phone,
    this.country,
    this.document,
    this.profile,
    this.password,
  });

  final String? fullName;
  final String? email;
  final String? phone;
  final String? country;
  final String? document;
  final String? profile;
  final String? password;
}

/// Validates the registration form and reports every invalid field.
/// Password strength is enforced by Cognito; only presence is checked here.
FieldErrors validateRegistration(RegistrationInput v) {
  final errors = <String, String>{};
  void put(String field, String? code) {
    if (code != null) errors[field] = code;
  }

  put('fullName', validateFullName(v.fullName));
  put('email', validateEmail(v.email));
  put('phone', validateE164(v.phone));
  put('country', validateCountry(v.country));
  put('document', validateDocument(v.document));
  put('profile', validateProfileChoice(v.profile));
  if (v.password == null || v.password!.isEmpty) {
    errors['password'] = ValidationCode.required;
  }
  return errors;
}

/// Profile edit form (full name, phone, country, document). Fields passed as
/// null are not being edited and are skipped.
FieldErrors validateProfileEdit({
  String? fullName,
  String? phone,
  String? country,
  String? document,
}) {
  final errors = <String, String>{};
  void put(String field, String? code) {
    if (code != null) errors[field] = code;
  }

  if (fullName != null) put('fullName', validateFullName(fullName));
  if (phone != null) put('phone', validateE164(phone));
  if (country != null) put('country', validateCountry(country));
  if (document != null) put('document', validateDocument(document));
  return errors;
}

import 'package:glados/glados.dart';

import 'package:belen_star/core/validation/validators.dart';

// Feature: flutter-web-client, Property 10: Identity and code validators
// **Validates: Requirements 5.1, 5.2, 6.5, 6.6, 7.3**

final _cfg = ExploreConfig(numRuns: 200);

bool _e164Oracle(String s) {
  if (s.length < 9 || s.length > 16 || s[0] != '+') return false;
  final d = s.substring(1);
  const digits = '0123456789';
  if (!d.split('').every(digits.contains)) return false;
  return d[0] != '0';
}

bool _countryOracle(String s) =>
    s.length == 2 &&
    s.codeUnits.every((c) => c >= 0x41 && c <= 0x5A);

bool _codeOracle(String s) =>
    s.length == 6 && s.codeUnits.every((c) => c >= 0x30 && c <= 0x39);

extension _Gens on Any {
  Generator<String> get phoneish => any.stringOf('+0123456789 a');
  Generator<String> get countryish => any.stringOf('ABZaz1 ');
  Generator<String> get codeish => any.stringOf('0123456789a ');
  Generator<String> get plainText => any.stringOf('abc XYZ');
}

void main() {
  Glados(any.phoneish, _cfg).test('E.164 accepts iff + and 8-15 digits, first 1-9',
      (s) {
    expect(isValidE164(s), _e164Oracle(s));
    expect(validateE164(s) == null, _e164Oracle(s));
  });

  Glados(any.countryish, _cfg).test('country accepts iff two uppercase letters',
      (s) {
    expect(isValidCountry(s), _countryOracle(s));
    expect(validateCountry(s) == null, _countryOracle(s));
  });

  Glados(any.codeish, _cfg).test('verification code accepts iff 6 digits', (s) {
    expect(isValidVerificationCode(s), _codeOracle(s));
    expect(validateVerificationCode(s) == null, _codeOracle(s));
  });

  Glados(any.intInRange(0, 400), _cfg).test('full name length 1..200', (n) {
    final v = 'a' * n;
    expect(validateFullName(v) == null, n >= 1 && n <= 200);
  });

  Glados(any.intInRange(0, 80), _cfg).test('document length 0..50', (n) {
    final v = 'a' * n;
    expect(validateDocument(v) == null, n <= 50);
  });

  Glados(any.intInRange(1, 300), _cfg).test('email length up to 254', (n) {
    // local part sized so total length is n (min shape "a@b.c" = 5 chars).
    final total = n < 5 ? 5 : n;
    final local = 'a' * (total - 4);
    final email = '$local@b.c';
    expect(validateEmail(email) == null, total <= 254);
  });

  Glados(any.plainText, _cfg).test('email without @ or dot domain is rejected',
      (s) {
    expect(validateEmail(s.replaceAll('@', '')) == null, isFalse);
    expect(validateEmail('$s@nodot') == null, isFalse);
  });

  Glados3(any.phoneish, any.countryish, any.intInRange(0, 260), _cfg).test(
      'registration reports an error for every invalid field', (phone, c, n) {
    final name = 'a' * (n % 260);
    final input = RegistrationInput(
      fullName: name,
      email: 'u@x.io',
      phone: phone,
      country: c,
      document: '',
      profile: 'Denunciante',
      password: 'pw',
    );
    final errors = validateRegistration(input);
    final expected = <String>{
      if (!_e164Oracle(phone)) 'phone',
      if (!_countryOracle(c)) 'country',
      if (name.isEmpty || name.length > 200) 'fullName',
    };
    expect(errors.keys.toSet(), expected);
  });
}

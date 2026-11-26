import 'package:belen_star/core/validation/case_form_validator.dart';
import 'package:glados/glados.dart';

final DateTime _now = DateTime.utc(2025, 6, 1, 12);

String _s(int n) => 'a' * n;

/// One field rule: a value at its limit (valid) and one past it (invalid).
class _Rule {
  const _Rule(this.field, this.valid, this.invalid);
  final String field;
  final CaseFormInput Function(CaseFormInput) valid;
  final CaseFormInput Function(CaseFormInput) invalid;
}

CaseFormInput _copy(
  CaseFormInput b, {
  String? fullName,
  List<String>? nicknames,
  int? age,
  String? gender,
  String? nationality,
  List<String>? languages,
  int? heightCm,
  String? notes,
  DateTime? lastSeenAt,
  double? lat,
  double? lon,
  String? address,
  String? clothing,
  String? policeReportStatus,
  String? contactPhone,
  String? contactEmail,
}) =>
    CaseFormInput(
      fullName: fullName ?? b.fullName,
      nicknames: nicknames ?? b.nicknames,
      age: age ?? b.age,
      gender: gender ?? b.gender,
      nationality: nationality ?? b.nationality,
      languages: languages ?? b.languages,
      heightCm: heightCm ?? b.heightCm,
      notes: notes ?? b.notes,
      lastSeenAt: lastSeenAt ?? b.lastSeenAt,
      lat: lat ?? b.lat,
      lon: lon ?? b.lon,
      address: address ?? b.address,
      clothing: clothing ?? b.clothing,
      policeReportStatus: policeReportStatus ?? b.policeReportStatus,
      contactFullName: b.contactFullName,
      contactPhone: contactPhone ?? b.contactPhone,
      contactEmail: contactEmail ?? b.contactEmail,
    );

final CaseFormInput _base = CaseFormInput(
  fullName: 'Ana',
  age: 10,
  gender: 'F',
  lastSeenAt: _now,
  lat: 14.6,
  lon: -90.5,
  address: 'Calle 1',
  clothing: 'Rojo',
  contactFullName: 'Luis',
  contactPhone: '+50255512345',
  contactEmail: 'a@b.co',
);

final List<_Rule> _rules = [
  _Rule('fullName', (b) => _copy(b, fullName: _s(200)),
      (b) => _copy(b, fullName: _s(201))),
  _Rule('age', (b) => _copy(b, age: 120), (b) => _copy(b, age: 121)),
  _Rule('gender', (b) => _copy(b, gender: _s(100)),
      (b) => _copy(b, gender: '  ')),
  _Rule('heightCm', (b) => _copy(b, heightCm: 20),
      (b) => _copy(b, heightCm: 19)),
  _Rule('lat', (b) => _copy(b, lat: 90), (b) => _copy(b, lat: 90.01)),
  _Rule('lon', (b) => _copy(b, lon: -180), (b) => _copy(b, lon: -180.01)),
  _Rule('address', (b) => _copy(b, address: _s(500)),
      (b) => _copy(b, address: _s(501))),
  _Rule('clothing', (b) => _copy(b, clothing: _s(1000)),
      (b) => _copy(b, clothing: _s(1001))),
  _Rule('nationality', (b) => _copy(b, nationality: _s(100)),
      (b) => _copy(b, nationality: _s(101))),
  _Rule('notes', (b) => _copy(b, notes: _s(2000)),
      (b) => _copy(b, notes: _s(2001))),
  _Rule('nicknames', (b) => _copy(b, nicknames: List.filled(10, _s(100))),
      (b) => _copy(b, nicknames: List.filled(11, 'x'))),
  _Rule('languages', (b) => _copy(b, languages: List.filled(10, _s(50))),
      (b) => _copy(b, languages: ['x', _s(51)])),
  _Rule('policeReportStatus', (b) => _copy(b, policeReportStatus: 'EN_TRAMITE'),
      (b) => _copy(b, policeReportStatus: 'OTRO')),
  _Rule('contactPhone', (b) => _copy(b, contactPhone: '+12345678'),
      (b) => _copy(b, contactPhone: '+1234567')),
  _Rule('contactEmail', (b) => _copy(b, contactEmail: 'x@y.zz'),
      (b) => _copy(b, contactEmail: 'no-at-sign')),
  _Rule(
      'lastSeenAt',
      (b) => _copy(b, lastSeenAt: _now.add(const Duration(minutes: 5))),
      (b) => _copy(b,
          lastSeenAt: _now.add(const Duration(minutes: 5, seconds: 1)))),
];

void main() {
  // Feature: flutter-web-client, Property 29: Case form validation
  // Validates: Requirements 10.6, 10.7, 10.8, 10.10, 11.3
  Glados(any.intInRange(0, 1 << _rules.length), ExploreConfig(numRuns: 200))
      .test('reports errors for exactly the fields past their limit', (mask) {
    var input = _base;
    final expected = <String>{};
    for (var i = 0; i < _rules.length; i++) {
      final bad = (mask >> i) & 1 == 1;
      input = bad ? _rules[i].invalid(input) : _rules[i].valid(input);
      if (bad) expected.add(_rules[i].field);
    }
    final errors = validateCaseForm(input, now: _now);
    expect(errors.keys.toSet(), expected);
  });

  test('required fields missing are reported (create and edit share it)', () {
    final errors =
        validateCaseForm(const CaseFormInput(), now: _now).keys.toSet();
    expect(errors, {
      'fullName',
      'age',
      'gender',
      'lastSeenAt',
      'lat',
      'lon',
      'address',
      'clothing',
      'contactFullName',
      'contactPhone',
      'contactEmail',
    });
    expect(validateCaseForm(_base, now: _now), isEmpty);
  });
}

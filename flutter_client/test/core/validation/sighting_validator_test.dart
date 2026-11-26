
import 'package:glados/glados.dart';

import 'package:belen_star/core/validation/sighting_validator.dart';

final _now = DateTime.utc(2025, 6, 1, 12);

String _text(Random r, int len) =>
    String.fromCharCodes(List.generate(len, (_) => 0x61 + r.nextInt(26)));

/// Builds a random sighting input and the set of fields expected to fail.
(SightingFormInput, Set<String>) _build(int seed) {
  final r = Random(seed);
  final bad = <String>{};
  bool flip() => r.nextBool();

  double? lat;
  if (flip()) {
    lat = -90 + r.nextDouble() * 180;
  } else {
    lat = r.nextBool() ? 90.0001 + r.nextDouble() * 500 : -90.0001 - r.nextDouble() * 500;
    bad.add('lat');
  }
  double? lon;
  if (flip()) {
    lon = -180 + r.nextDouble() * 360;
  } else {
    lon = r.nextBool() ? 180.0001 + r.nextDouble() * 500 : -180.0001 - r.nextDouble() * 500;
    bad.add('lon');
  }

  String? address;
  if (flip()) {
    address = _text(r, r.nextInt(301));
  } else {
    address = _text(r, 301 + r.nextInt(50));
    bad.add('address');
  }

  String description;
  if (flip()) {
    description = _text(r, 5 + r.nextInt(3000 - 5 + 1));
  } else {
    description = r.nextBool() ? _text(r, r.nextInt(5)) : _text(r, 3001 + r.nextInt(50));
    bad.add('description');
  }

  DateTime? seenAt;
  if (flip()) {
    seenAt = r.nextBool() ? null : _now.subtract(Duration(minutes: r.nextInt(100000)));
  } else {
    seenAt = _now.add(Duration(minutes: 1 + r.nextInt(100000)));
    bad.add('seenAt');
  }

  String? email;
  if (flip()) {
    email = '${_text(r, 1 + r.nextInt(20))}@${_text(r, 1 + r.nextInt(20))}.com';
  } else {
    email = '${_text(r, 250)}@example.com';
    bad.add('reporterEmail');
  }

  String? phone;
  if (flip()) {
    phone = '+${1 + r.nextInt(9)}${List.generate(7 + r.nextInt(8), (_) => r.nextInt(10)).join()}';
  } else {
    phone = r.nextBool() ? '0123456789' : '+${List.generate(16, (_) => 1 + r.nextInt(9)).join()}';
    bad.add('reporterPhone');
  }

  String? name;
  if (flip()) {
    name = r.nextBool() ? null : _text(r, r.nextInt(101));
  } else {
    name = _text(r, 101 + r.nextInt(30));
    bad.add('reporterName');
  }

  int media;
  if (flip()) {
    media = 1 + r.nextInt(10);
  } else {
    media = r.nextBool() ? -r.nextInt(3) : 11 + r.nextInt(10);
    bad.add('media');
  }

  return (
    SightingFormInput(
      lat: lat,
      lon: lon,
      address: address,
      description: description,
      seenAt: seenAt,
      reporterEmail: email,
      reporterPhone: phone,
      reporterName: name,
      mediaCount: media,
    ),
    bad,
  );
}

void main() {
  group('Sighting form validation', () {
    // Feature: flutter-web-client, Property 35: Sighting form validation
    // **Validates: Requirements 13.1, 13.6**
    Glados(any.positiveIntOrZero, ExploreConfig(numRuns: 200)).test(
      'accepts iff all fields valid and reports every violating field',
      (seed) {
        final (input, bad) = _build(seed);
        final errors = validateSighting(input, now: _now);
        expect(errors.keys.toSet(), bad);
        expect(errors.isEmpty, bad.isEmpty);
      },
    );

    test('boundary values are accepted', () {
      final errors = validateSighting(
        SightingFormInput(
          lat: 90,
          lon: -180,
          address: _text(Random(1), 300),
          description: 'abcde',
          seenAt: _now,
          reporterEmail: 'a@b.co',
          reporterPhone: '+12345678',
          reporterName: _text(Random(2), 100),
          mediaCount: 10,
        ),
        now: _now,
      );
      expect(errors, isEmpty);
    });
  });
}

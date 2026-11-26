import 'dart:convert';

import 'package:glados/glados.dart';

import 'package:belen_star/core/models/models.dart';

// Feature: flutter-web-client, Property 19: Model JSON round trip and field hygiene
// **Validates: Requirements 9.4, 9.9, 15.10, 15.11, 17.3, 17.5**

final _config = ExploreConfig(numRuns: 150);

const _chars = 'abcXYZ019 _-áñ€漢';

String _s(Random r, [int max = 12]) =>
    String.fromCharCodes(
        [for (var i = 0, n = r.nextInt(max + 1); i < n; i++) _chars.runes.elementAt(r.nextInt(_chars.runes.length))]);

String? _sn(Random r) => r.nextBool() ? _s(r) : null;

/// Presigned-like URL with query characters that must survive verbatim.
String _url(Random r) =>
    'https://b.s3.amazonaws.com/k/${_s(r, 6).replaceAll(' ', '')}.jpg'
    '?X-Amz-Signature=${r.nextInt(1 << 30).toRadixString(16)}&a=b%2Fc%3D&X-Amz-Expires=${r.nextInt(900)}';

DateTime _d(Random r) => DateTime.fromMillisecondsSinceEpoch(
    r.nextInt(1 << 31) * 1000 + r.nextInt(1000),
    isUtc: true);

DateTime? _dn(Random r) => r.nextBool() ? _d(r) : null;

double _dbl(Random r) => (r.nextDouble() - 0.5) * 360;

double? _dbln(Random r) => r.nextBool() ? _dbl(r) : null;

List<String> _list(Random r) => [for (var i = 0; i < r.nextInt(4); i++) _s(r)];

Map<String, int> _imap(Random r) => {
      for (var i = 0; i < r.nextInt(4); i++) 'k${r.nextInt(50)}': r.nextInt(1000),
    };

PublishResult _pub(Random r, Channel c) => PublishResult(
      channel: c,
      status: PublishStatus.values[r.nextInt(PublishStatus.values.length)],
      reason: _sn(r),
      step: _sn(r),
      message: _sn(r),
      timestamp: _dn(r),
    );

CaseData _caseData(Random r) => CaseData(
      fullName: _s(r),
      nicknames: _list(r),
      age: r.nextInt(120),
      birthDate: _sn(r),
      gender: _s(r),
      nationality: _sn(r),
      languages: _list(r),
      heightCm: r.nextBool() ? r.nextInt(220) : null,
      build: _sn(r),
      hair: _sn(r),
      facialFeatures: _sn(r),
      skinTone: _sn(r),
      distinguishingMarks: _list(r),
      lastSeenAt: _d(r),
      lat: _dbl(r),
      lon: _dbl(r),
      address: _s(r),
      clothing: _s(r),
      circumstances: _sn(r),
      needsUrgentMedication: r.nextBool(),
      medicationDetails: _sn(r),
      physicalDisabilities: _sn(r),
      cognitiveConditions: _sn(r),
      notes: _sn(r),
      policeReportStatus: _s(r).isEmpty ? 'NO_REPORTADO' : _s(r),
      officialCaseNumber: _sn(r),
      contact: ComplainantContact(
          fullName: _s(r), phone: _s(r), email: _s(r)),
    );

CaseRecord _record(Random r) => CaseRecord(
      caseId: _s(r),
      ownerSub: _s(r),
      status: _s(r),
      data: _caseData(r),
      media: MediaInfo(
        mainPhotoKey: _sn(r),
        mainPhotoUrl: r.nextBool() ? _url(r) : null,
        secondaryKeys: _list(r),
        secondaryUrls: [for (var i = 0; i < r.nextInt(4); i++) _url(r)],
      ),
      publishResults: r.nextBool()
          ? {
              for (final c in Channel.values)
                if (r.nextBool()) c: _pub(r, c),
            }
          : null,
      createdAt: _d(r),
      updatedAt: _d(r),
    );

Sighting _sighting(Random r) => Sighting(
      sightingId: _s(r),
      lat: _dbl(r),
      lon: _dbl(r),
      address: _sn(r),
      description: _s(r),
      seenAt: _dn(r),
      reportedAt: _d(r),
      matchScore: _dbln(r),
      likelyMatch: r.nextBool(),
      media: [
        for (var i = 0; i < r.nextInt(4); i++)
          SightingMedia(url: _url(r), status: _s(r)),
      ],
      reporter: ReporterInfo(email: _s(r), phone: _s(r), name: _sn(r)),
    );

UserProfile _profile(Random r) => UserProfile(
      userSub: _s(r),
      fullName: _s(r),
      email: _s(r),
      phone: _s(r),
      country: _s(r),
      profile: _s(r),
      status: _s(r),
      whatsappVerified: r.nextBool(),
      document: _sn(r),
    );

AdminStats _stats(Random r) => AdminStats(
      from: _s(r),
      to: _s(r),
      casesCreated: r.nextInt(1000),
      statusChanges: r.nextInt(1000),
      sightingsReported: r.nextInt(1000),
      posterGenerations: r.nextInt(1000),
      reportGenerations: r.nextInt(1000),
      posterByResult: _imap(r),
      reportByResult: _imap(r),
      publishAttempts: PublishAttempts(
          total: r.nextInt(1000), byChannel: _imap(r), byResult: _imap(r)),
      notifications: {
        for (var i = 0; i < r.nextInt(3); i++) 'n${r.nextInt(9)}': _imap(r),
      },
    );

Map<String, dynamic> _wire(Map<String, dynamic> j) =>
    jsonDecode(jsonEncode(j)) as Map<String, dynamic>;

void main() {
  Glados(any.int, _config).test('CaseRecord round trip, URLs verbatim', (seed) {
    final x = _record(Random(seed));
    final y = CaseRecord.fromJson(_wire(x.toJson()));
    expect(y, equals(x));
    expect(y.media.mainPhotoUrl, x.media.mainPhotoUrl);
    expect(y.media.secondaryUrls, x.media.secondaryUrls);
    expect(y.createdAt.isUtc, isTrue);
  });

  Glados(any.int, _config).test('Sighting round trip, URLs verbatim', (seed) {
    final x = _sighting(Random(seed));
    final y = Sighting.fromJson(_wire(x.toJson()));
    expect(y, equals(x));
    expect([for (final m in y.media) m.url], [for (final m in x.media) m.url]);
  });

  Glados(any.int, _config).test('UserProfile round trip', (seed) {
    final x = _profile(Random(seed));
    expect(UserProfile.fromJson(_wire(x.toJson())), equals(x));
  });

  Glados(any.int, _config).test('AdminStats round trip', (seed) {
    final x = _stats(Random(seed));
    expect(AdminStats.fromJson(_wire(x.toJson())), equals(x));
  });

  Glados(any.int, _config).test('PublishResult round trip', (seed) {
    final r = Random(seed);
    final x = _pub(r, Channel.values[r.nextInt(Channel.values.length)]);
    expect(PublishResult.tryFromJson(_wire(x.toJson())), equals(x));
  });

  Glados(any.int, _config).test('PublicCase drops contact/medical/official number',
      (seed) {
    final r = Random(seed);
    final marker = 'SECRET${r.nextInt(1 << 30)}';
    final base = PublicCase(
      caseId: _s(r),
      fullName: _s(r),
      age: r.nextBool() ? r.nextInt(120) : null,
      gender: _sn(r),
      photoUrl: r.nextBool() ? _url(r) : null,
      lastSeenAddress: _sn(r),
      status: _sn(r),
      lastSeenAt: _dn(r),
      lat: _dbln(r),
      lon: _dbln(r),
      distanceKm: _dbln(r),
    );
    final json = {
      ...base.toJson(),
      'complainant': {'fullName': marker, 'phone': marker, 'email': marker},
      'contact': marker,
      'phone': marker,
      'email': marker,
      'medical': {'notes': marker, 'medicationDetails': marker},
      'legal': {'officialCaseNumber': marker},
      'officialCaseNumber': marker,
      'document': marker,
    };
    final y = PublicCase.fromJson(_wire(json));
    expect(y, equals(base));
    expect(y.photoUrl, base.photoUrl);
    expect(jsonEncode(y.toJson()).contains(marker), isFalse);
    expect(y.props.any((p) => p == marker), isFalse);
  });

  Glados(any.int, _config).test('AdminUser exposes no document', (seed) {
    final r = Random(seed);
    final marker = 'DOC${r.nextInt(1 << 30)}';
    final x = AdminUser(
      userSub: _s(r),
      fullName: _s(r),
      email: _s(r),
      phone: _s(r),
      country: _s(r),
      profile: _s(r),
      status: _s(r),
      whatsappVerified: r.nextBool(),
    );
    final y = AdminUser.fromJson(_wire({...x.toJson(), 'document': marker}));
    expect(y, equals(x));
    expect(y.toJson().containsKey('document'), isFalse);
    expect(jsonEncode(y.toJson()).contains(marker), isFalse);
    expect(y.props.any((p) => p == marker), isFalse);
  });

  Glados(any.int, _config).test('CaseToken toString never prints the token',
      (seed) {
    final r = Random(seed);
    final t = CaseToken(value: 'TOK${r.nextInt(1 << 30)}', expiresAt: _d(r));
    expect(t.toString().contains(t.value), isFalse);
  });
}

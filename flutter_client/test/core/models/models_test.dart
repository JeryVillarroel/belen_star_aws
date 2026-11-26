import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/models.dart';

void main() {
  test('empty JSON never throws and yields defaults', () {
    expect(UserProfile.fromJson({}).whatsappVerified, isFalse);
    expect(AdminUser.fromJson({}).userSub, '');
    expect(PublicCase.fromJson({}).caseId, '');
    expect(CaseRecord.fromJson({}).data.contact.phone, '');
    expect(HistoryEntry.fromJson({}).eventType, '');
    expect(Sighting.fromJson({}).media, isEmpty);
    expect(ReportResult.fromJson({}).pages, 0);
    expect(AdminStats.fromJson({}).publishAttempts.total, 0);
    expect(Session.fromJson({}).idToken, '');
    expect(MapMarker.fromJson({}).kind, MarkerKind.lastSeen);
    expect(SightingFilter.fromJson({}).kind, FilterKind.all);
    expect(CaseToken.fromJson({}).value, '');
  });

  test('AdminUser drops and never emits document', () {
    final u = AdminUser.fromJson({'userSub': 'a', 'document': '123'});
    expect(u.toJson().containsKey('document'), isFalse);
  });

  test('PublicCase keeps no contact, medical or official number', () {
    final p = PublicCase.fromJson({
      'caseId': 'c',
      'fullName': 'N',
      'complainant': {'phone': '+5025551'},
      'medical': {'notes': 'x'},
      'legal': {'officialCaseNumber': '9'},
      'location': {'lat': 1, 'lon': 2, 'address': 'A'},
    });
    final s = p.toJson().toString();
    expect(s.contains('complainant'), isFalse);
    expect(s.contains('medical'), isFalse);
    expect(s.contains('officialCaseNumber'), isFalse);
    expect(p.lastSeenAddress, 'A');
    expect(p.lat, 1.0);
  });

  test('CaseRecord parses the API shape and round-trips', () {
    final r = CaseRecord.fromJson({
      'caseId': 'c1',
      'ownerSub': 'o',
      'status': 'ACTIVO',
      'createdAt': '2026-01-01T00:00:00.000Z',
      'person': {'fullName': 'Ana', 'age': 9, 'gender': 'F'},
      'disappearance': {
        'lastSeenAt': '2026-01-01T00:00:00.000Z',
        'location': {'lat': 14.6, 'lon': -90.5, 'address': 'X'},
        'clothing': 'azul',
      },
      'complainant': {'fullName': 'M', 'phone': '+50255512345', 'email': 'a@b.c'},
      'media': {'mainPhotoKey': 'k'},
      'mainPhotoUrl': 'https://s3/x?sig=1',
      'publishResults': {
        'facebook': {'status': 'failed', 'step': 's', 'attemptedAt': '2026-01-02T00:00:00Z'}
      },
      'extra': 1,
    });
    expect(r.media.mainPhotoUrl, 'https://s3/x?sig=1');
    expect(r.publishResults![Channel.facebook]!.failed, isTrue);
    expect(CaseRecord.fromJson(r.toJson()), r);
  });

  test('Sighting zips media URLs with analysis status', () {
    final s = Sighting.fromJson({
      'sightingId': 's',
      'location': {'lat': 1, 'lon': 2},
      'mediaKeys': ['a', 'b'],
      'mediaUrls': ['ua', 'ub'],
      'matchDetails': {
        'items': [
          {'key': 'b', 'status': 'SIN_ROSTRO_DETECTADO'}
        ]
      },
      'matchScore': null,
      'createdAt': '2026-01-01T00:00:00Z',
    });
    expect(s.media.map((m) => m.status), ['', 'SIN_ROSTRO_DETECTADO']);
    expect(s.matchScore, isNull);
    expect(Sighting.fromJson(s.toJson()), s);
  });

  test('AdminStats parses backend shape and round-trips', () {
    final a = AdminStats.fromJson({
      'from': '2026-01-01',
      'to': '2026-01-31',
      'casesCreated': 3,
      'publishAttempts': {
        'total': 2,
        'byChannel': {'facebook': 2},
        'byResult': {'success': 2}
      },
      'notifications': {
        'byChannel': {'whatsapp': 1},
        'byResult': {'sent': 1}
      },
      'posterGenerations': {
        'byResult': {'success': 4}
      },
    });
    expect(a.posterGenerations, 4);
    expect(AdminStats.fromJson(a.toJson()), a);
  });

  test('HistoryEntry reads wire and design names', () {
    final h = HistoryEntry.fromJson({
      'type': 'STATUS_CHANGED',
      'fromStatus': 'ACTIVO',
      'toStatus': 'CERRADO',
      'by': 'u',
      'ts': '2026-01-01T00:00:00Z',
    });
    expect(h.newStatus, 'CERRADO');
    expect(HistoryEntry.fromJson(h.toJson()), h);
  });
}

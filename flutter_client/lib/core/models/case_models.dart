import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/publish_models.dart';

enum CaseStatus {
  activo('ACTIVO'),
  enInvestigacion('EN_INVESTIGACION'),
  encontrado('ENCONTRADO'),
  cerrado('CERRADO');

  const CaseStatus(this.wire);

  final String wire;

  static CaseStatus? tryParse(Object? v) {
    for (final s in CaseStatus.values) {
      if (s.wire == v) return s;
    }
    return null;
  }
}

/// Item of the Portal list (`GET /public/cases`). It has no complainant
/// contact, medical data, or official case number (Requirement 17.5).
class PublicCase extends Equatable {
  const PublicCase({
    required this.caseId,
    required this.fullName,
    this.age,
    this.gender,
    this.photoUrl,
    this.lastSeenAddress,
    this.status,
    this.lastSeenAt,
    this.lat,
    this.lon,
    this.distanceKm,
    this.country,
  });

  factory PublicCase.fromJson(Map<String, dynamic> json) {
    final loc = asMap(json['location']);
    return PublicCase(
      caseId: str(json['caseId']),
      fullName: str(json['fullName']),
      age: intOrNull(json['age']),
      gender: strOrNull(json['gender']),
      photoUrl: strOrNull(json['photoUrl']),
      lastSeenAddress:
          strOrNull(json['lastSeenAddress']) ?? strOrNull(loc['address']),
      status: strOrNull(json['status']),
      lastSeenAt: dateOrNull(json['lastSeenAt']),
      lat: doubleOrNull(json['lat'] ?? loc['lat']),
      lon: doubleOrNull(json['lon'] ?? loc['lon']),
      distanceKm: doubleOrNull(json['distanceKm']),
      country: strOrNull(json['country']),
    );
  }

  final String caseId;
  final String fullName;
  final int? age;
  final String? gender;
  final String? photoUrl;
  final String? lastSeenAddress;
  final String? status;
  final DateTime? lastSeenAt;
  final double? lat;
  final double? lon;
  final double? distanceKm;

  /// ISO 3166-1 alpha-2 code; absent on legacy cases.
  final String? country;

  Map<String, dynamic> toJson() => compact({
        'caseId': caseId,
        'fullName': fullName,
        'age': age,
        'gender': gender,
        'photoUrl': photoUrl,
        'lastSeenAddress': lastSeenAddress,
        'status': status,
        'lastSeenAt': isoOrNull(lastSeenAt),
        'lat': lat,
        'lon': lon,
        'distanceKm': distanceKm,
        'country': country,
      });

  @override
  List<Object?> get props => [
        caseId,
        fullName,
        age,
        gender,
        photoUrl,
        lastSeenAddress,
        status,
        lastSeenAt,
        lat,
        lon,
        distanceKm,
        country,
      ];
}

class ComplainantContact extends Equatable {
  const ComplainantContact({
    this.fullName = '',
    this.phone = '',
    this.email = '',
  });

  factory ComplainantContact.fromJson(Map<String, dynamic> json) =>
      ComplainantContact(
        fullName: str(json['fullName']),
        phone: str(json['phone']),
        email: str(json['email']),
      );

  final String fullName;
  final String phone;
  final String email;

  Map<String, dynamic> toJson() =>
      {'fullName': fullName, 'phone': phone, 'email': email};

  @override
  List<Object?> get props => [fullName, phone, email];
}

/// Case data of Requirement 10.6. The wire format is grouped
/// (`person`, `physical`, `disappearance`, `medical`, `legal`, `complainant`);
/// the Dart fields are flat. `toJson` is the body of `POST /cases` and
/// `PUT /cases/{caseId}`: it carries Case_Data keys only.
class CaseData extends Equatable {
  const CaseData({
    required this.fullName,
    required this.age,
    required this.gender,
    required this.lastSeenAt,
    required this.lat,
    required this.lon,
    required this.address,
    required this.clothing,
    required this.contact,
    this.nicknames = const [],
    this.birthDate,
    this.nationality,
    this.languages = const [],
    this.heightCm,
    this.build,
    this.hair,
    this.facialFeatures,
    this.skinTone,
    this.distinguishingMarks = const [],
    this.circumstances,
    this.needsUrgentMedication = false,
    this.medicationDetails,
    this.physicalDisabilities,
    this.cognitiveConditions,
    this.notes,
    this.policeReportStatus = 'NO_REPORTADO',
    this.officialCaseNumber,
    this.country,
  });

  factory CaseData.fromJson(Map<String, dynamic> json) {
    final p = asMap(json['person']);
    final ph = asMap(json['physical']);
    final d = asMap(json['disappearance']);
    final loc = asMap(d['location']);
    final m = asMap(json['medical']);
    final l = asMap(json['legal']);
    return CaseData(
      fullName: str(p['fullName']),
      nicknames: stringList(p['nicknames']),
      age: intOr(p['age']),
      birthDate: strOrNull(p['birthDate']),
      gender: str(p['gender']),
      nationality: strOrNull(p['nationality']),
      languages: stringList(p['languages']),
      heightCm: intOrNull(ph['heightCm']),
      build: strOrNull(ph['build']),
      hair: strOrNull(ph['hair']),
      facialFeatures: strOrNull(ph['facialFeatures']),
      skinTone: strOrNull(ph['skinTone']),
      distinguishingMarks: stringList(ph['distinguishingMarks']),
      lastSeenAt: dateOr(d['lastSeenAt']),
      lat: doubleOr(loc['lat']),
      lon: doubleOr(loc['lon']),
      address: str(loc['address']),
      clothing: str(d['clothing']),
      circumstances: strOrNull(d['circumstances']),
      needsUrgentMedication: boolOr(m['needsUrgentMedication']),
      medicationDetails: strOrNull(m['medicationDetails']),
      physicalDisabilities: strOrNull(m['physicalDisabilities']),
      cognitiveConditions: strOrNull(m['cognitiveConditions']),
      notes: strOrNull(m['notes']),
      policeReportStatus:
          strOrNull(l['policeReportStatus']) ?? 'NO_REPORTADO',
      officialCaseNumber: strOrNull(l['officialCaseNumber']),
      contact: ComplainantContact.fromJson(asMap(json['complainant'])),
      country: strOrNull(json['country']),
    );
  }

  final String fullName;
  final List<String> nicknames;
  final int age;
  final String? birthDate;
  final String gender;
  final String? nationality;
  final List<String> languages;
  final int? heightCm;
  final String? build;
  final String? hair;
  final String? facialFeatures;
  final String? skinTone;
  final List<String> distinguishingMarks;
  final DateTime lastSeenAt;
  final double lat;
  final double lon;
  final String address;
  final String clothing;
  final String? circumstances;
  final bool needsUrgentMedication;
  final String? medicationDetails;
  final String? physicalDisabilities;
  final String? cognitiveConditions;
  final String? notes;
  final String policeReportStatus;
  final String? officialCaseNumber;
  final ComplainantContact contact;

  /// ISO 3166-1 alpha-2 code; absent on legacy cases.
  final String? country;

  Map<String, dynamic> toJson() => {
        if (country != null) 'country': country,
        'person': compact({
          'fullName': fullName,
          'nicknames': nicknames,
          'age': age,
          'birthDate': birthDate,
          'gender': gender,
          'nationality': nationality,
          'languages': languages,
        }),
        'physical': compact({
          'heightCm': heightCm,
          'build': build,
          'hair': hair,
          'facialFeatures': facialFeatures,
          'skinTone': skinTone,
          'distinguishingMarks': distinguishingMarks,
        }),
        'disappearance': compact({
          'lastSeenAt': lastSeenAt.toUtc().toIso8601String(),
          'location': {'lat': lat, 'lon': lon, 'address': address},
          'clothing': clothing,
          'circumstances': circumstances,
        }),
        'medical': compact({
          'needsUrgentMedication': needsUrgentMedication,
          'medicationDetails': medicationDetails,
          'physicalDisabilities': physicalDisabilities,
          'cognitiveConditions': cognitiveConditions,
          'notes': notes,
        }),
        'legal': compact({
          'policeReportStatus': policeReportStatus,
          'officialCaseNumber': officialCaseNumber,
        }),
        'complainant': contact.toJson(),
      };

  @override
  List<Object?> get props => [
        fullName,
        nicknames,
        age,
        birthDate,
        gender,
        nationality,
        languages,
        heightCm,
        build,
        hair,
        facialFeatures,
        skinTone,
        distinguishingMarks,
        lastSeenAt,
        lat,
        lon,
        address,
        clothing,
        circumstances,
        needsUrgentMedication,
        medicationDetails,
        physicalDisabilities,
        cognitiveConditions,
        notes,
        policeReportStatus,
        officialCaseNumber,
        contact,
        country,
      ];
}

/// Media of a case. URLs are the presigned URLs returned by the API and are
/// stored verbatim (Requirement 9.9).
class MediaInfo extends Equatable {
  const MediaInfo({
    this.mainPhotoKey,
    this.mainPhotoUrl,
    this.secondaryKeys = const [],
    this.secondaryUrls = const [],
  });

  factory MediaInfo.fromJson(Map<String, dynamic> json,
          {Object? mainPhotoUrl}) =>
      MediaInfo(
        mainPhotoKey: strOrNull(json['mainPhotoKey']),
        mainPhotoUrl: strOrNull(mainPhotoUrl ?? json['mainPhotoUrl']),
        secondaryKeys: stringList(json['secondaryKeys']),
        secondaryUrls: stringList(json['secondaryUrls']),
      );

  final String? mainPhotoKey;
  final String? mainPhotoUrl;
  final List<String> secondaryKeys;
  final List<String> secondaryUrls;

  Map<String, dynamic> toJson() => compact({
        'mainPhotoKey': mainPhotoKey,
        'mainPhotoUrl': mainPhotoUrl,
        'secondaryKeys': secondaryKeys,
        'secondaryUrls': secondaryUrls,
      });

  @override
  List<Object?> get props =>
      [mainPhotoKey, mainPhotoUrl, secondaryKeys, secondaryUrls];
}

/// Case as returned by `GET /cases/{caseId}`.
class CaseRecord extends Equatable {
  const CaseRecord({
    required this.caseId,
    required this.ownerSub,
    required this.status,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
    this.media = const MediaInfo(),
    this.publishResults,
    this.sightingCount,
    this.likelyMatchCount,
  });

  factory CaseRecord.fromJson(Map<String, dynamic> json) {
    final created = dateOr(json['createdAt']);
    return CaseRecord(
      caseId: str(json['caseId']),
      ownerSub: str(json['ownerSub']),
      status: str(json['status']),
      data: CaseData.fromJson(json),
      media: MediaInfo.fromJson(asMap(json['media']),
          mainPhotoUrl: json['mainPhotoUrl']),
      publishResults: json['publishResults'] is Map
          ? parsePublishResults(json['publishResults'])
          : null,
      sightingCount: intOrNull(json['sightingCount']),
      likelyMatchCount: intOrNull(json['likelyMatchCount']),
      createdAt: created,
      updatedAt: dateOrNull(json['updatedAt']) ?? created,
    );
  }

  final String caseId;
  final String ownerSub;
  final String status;
  final CaseData data;
  final MediaInfo media;

  /// Present only for the Case_Owner (Requirement 9.6).
  final Map<Channel, PublishResult>? publishResults;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Sighting summary of `GET /cases` for staff callers; null when absent.
  final int? sightingCount;
  final int? likelyMatchCount;

  Map<String, dynamic> toJson() => {
        'caseId': caseId,
        'ownerSub': ownerSub,
        'status': status,
        ...data.toJson(),
        'media': compact({
          'mainPhotoKey': media.mainPhotoKey,
          'mainPhotoUrl': media.mainPhotoUrl,
          'secondaryKeys': media.secondaryKeys,
          'secondaryUrls': media.secondaryUrls,
        }),
        if (publishResults != null)
          'publishResults': publishResultsToJson(publishResults!),
        if (sightingCount != null) 'sightingCount': sightingCount,
        if (likelyMatchCount != null) 'likelyMatchCount': likelyMatchCount,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  @override
  List<Object?> get props => [
        caseId,
        ownerSub,
        status,
        data,
        media,
        publishResults,
        sightingCount,
        likelyMatchCount,
        createdAt,
        updatedAt,
      ];
}

/// Entry of `GET /cases/{caseId}/history`.
class HistoryEntry extends Equatable {
  const HistoryEntry({
    required this.eventType,
    required this.timestamp,
    this.previousStatus,
    this.newStatus,
    this.note,
    this.author,
    this.changedFields = const [],
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        eventType: str(json['type'] ?? json['eventType']),
        previousStatus:
            strOrNull(json['fromStatus'] ?? json['previousStatus']),
        newStatus: strOrNull(json['toStatus'] ?? json['newStatus']),
        note: strOrNull(json['note']),
        author: strOrNull(json['by'] ?? json['author']),
        timestamp: dateOr(json['ts'] ?? json['timestamp']),
        changedFields: stringList(json['changedFields']),
      );

  final String eventType;
  final String? previousStatus;
  final String? newStatus;
  final String? note;
  final String? author;
  final DateTime timestamp;
  final List<String> changedFields;

  Map<String, dynamic> toJson() => compact({
        'type': eventType,
        'fromStatus': previousStatus,
        'toStatus': newStatus,
        'note': note,
        'by': author,
        'ts': timestamp.toUtc().toIso8601String(),
        'changedFields': changedFields,
      });

  @override
  List<Object?> get props => [
        eventType,
        previousStatus,
        newStatus,
        note,
        author,
        timestamp,
        changedFields,
      ];
}

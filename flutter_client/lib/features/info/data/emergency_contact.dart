import 'package:equatable/equatable.dart';

import '../../../core/models/json_helpers.dart';

/// An emergency or support contact returned by `GET /public/info-content`.
class EmergencyContact extends Equatable {
  const EmergencyContact({
    required this.contactId,
    required this.countryCode,
    required this.category,
    required this.nameEs,
    required this.nameEn,
    this.notesEs,
    this.notesEn,
    this.phone,
    this.url,
    this.languages = const <String>[],
    this.tags = const <String>[],
    this.isExample = false,
    this.sourceName,
    this.sourceUrl,
    this.verifiedAt,
  });

  factory EmergencyContact.fromJson(Map<String, dynamic> json) {
    final name = asMap(json['name']);
    final notes = asMap(json['notes']);
    return EmergencyContact(
      contactId: str(json['contactId']),
      countryCode: str(json['countryCode']),
      category: str(json['category']),
      nameEs: str(name['es']),
      nameEn: str(name['en']),
      notesEs: strOrNull(notes['es']),
      notesEn: strOrNull(notes['en']),
      phone: strOrNull(json['phone']),
      url: strOrNull(json['url']),
      languages: stringList(json['languages']),
      tags: stringList(json['tags']),
      isExample: boolOr(json['isExample']),
      sourceName: strOrNull(json['sourceName']),
      sourceUrl: strOrNull(json['sourceUrl']),
      verifiedAt: strOrNull(json['verifiedAt']),
    );
  }

  Map<String, dynamic> toJson() => compact({
        'contactId': contactId,
        'countryCode': countryCode,
        'category': category,
        'name': {'es': nameEs, 'en': nameEn},
        'notes': (notesEs == null && notesEn == null)
            ? null
            : compact({'es': notesEs, 'en': notesEn}),
        'phone': phone,
        'url': url,
        'languages': languages,
        'tags': tags,
        'isExample': isExample,
        'sourceName': sourceName,
        'sourceUrl': sourceUrl,
        'verifiedAt': verifiedAt,
      });

  final String contactId;
  final String countryCode;
  final String category;
  final String nameEs;
  final String nameEn;
  final String? notesEs;
  final String? notesEn;
  final String? phone;
  final String? url;
  final List<String> languages;
  final List<String> tags;
  final bool isExample;
  final String? sourceName;
  final String? sourceUrl;

  /// ISO 8601 date (`YYYY-MM-DD`) of the last verification, if any.
  final String? verifiedAt;

  @override
  List<Object?> get props => [
        contactId,
        countryCode,
        category,
        nameEs,
        nameEn,
        notesEs,
        notesEn,
        phone,
        url,
        languages,
        tags,
        isExample,
        sourceName,
        sourceUrl,
        verifiedAt,
      ];
}

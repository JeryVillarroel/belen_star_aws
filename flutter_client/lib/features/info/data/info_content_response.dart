import 'package:equatable/equatable.dart';

import '../../../core/models/json_helpers.dart';
import 'emergency_contact.dart';
import 'site_config.dart';
import 'source_entry.dart';

/// Body of `GET /public/info-content`.
///
/// An envelope that is not a JSON object, or whose `contacts` is not a list,
/// throws a [FormatException]; the repository treats that as malformed.
/// Individual malformed items degrade field by field instead.
class InfoContentResponse extends Equatable {
  const InfoContentResponse({
    required this.contacts,
    required this.config,
    required this.sources,
    this.version,
  });

  /// Parses an arbitrary decoded body, throwing [FormatException] if it is
  /// not a valid envelope.
  factory InfoContentResponse.parse(Object? body) {
    if (body is! Map) {
      throw const FormatException('Info content envelope is not an object');
    }
    return InfoContentResponse.fromJson(asMap(body));
  }

  factory InfoContentResponse.fromJson(Map<String, dynamic> json) {
    if (json['contacts'] is! List) {
      throw const FormatException('Info content "contacts" is not a list');
    }
    return InfoContentResponse(
      contacts: mapList(json['contacts'])
          .map(EmergencyContact.fromJson)
          .toList(),
      config: SiteConfig.fromJson(asMap(json['config'])),
      sources: mapList(json['sources']).map(SourceEntry.fromJson).toList(),
      version: strOrNull(json['version']),
    );
  }

  Map<String, dynamic> toJson() => compact({
    'contacts': contacts.map((c) => c.toJson()).toList(),
    'config': config.toJson(),
    'sources': sources.map((s) => s.toJson()).toList(),
    'version': version,
  });

  final List<EmergencyContact> contacts;
  final SiteConfig config;
  final List<SourceEntry> sources;

  /// Maximum `updatedAt` across the returned items.
  final String? version;

  @override
  List<Object?> get props => [contacts, config, sources, version];
}

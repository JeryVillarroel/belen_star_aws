import 'package:equatable/equatable.dart';

import '../../../core/models/json_helpers.dart';

/// Site-wide configuration (contact email and expected response time).
class SiteConfig extends Equatable {
  const SiteConfig({
    this.contactEmail,
    this.responseTimeTextEs = '',
    this.responseTimeTextEn = '',
    this.version,
  });

  factory SiteConfig.fromJson(Map<String, dynamic> json) {
    final rt = asMap(json['responseTimeText']);
    return SiteConfig(
      contactEmail: strOrNull(json['contactEmail']),
      responseTimeTextEs: str(rt['es']),
      responseTimeTextEn: str(rt['en']),
      version: strOrNull(json['version']),
    );
  }

  Map<String, dynamic> toJson() => compact({
        'contactEmail': contactEmail,
        'responseTimeText': {
          'es': responseTimeTextEs,
          'en': responseTimeTextEn,
        },
        'version': version,
      });

  final String? contactEmail;
  final String responseTimeTextEs;
  final String responseTimeTextEn;
  final String? version;

  @override
  List<Object?> get props =>
      [contactEmail, responseTimeTextEs, responseTimeTextEn, version];
}

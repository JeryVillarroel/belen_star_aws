import 'package:equatable/equatable.dart';

import '../../../core/models/json_helpers.dart';

/// A Reference_Registry entry: an external source consulted for the content.
class SourceEntry extends Equatable {
  const SourceEntry({
    required this.sourceKey,
    required this.sourceName,
    this.sourceUrl,
    this.consultedAt,
  });

  factory SourceEntry.fromJson(Map<String, dynamic> json) => SourceEntry(
        sourceKey: str(json['sourceKey']),
        sourceName: str(json['sourceName']),
        sourceUrl: strOrNull(json['sourceUrl']),
        consultedAt: strOrNull(json['consultedAt']),
      );

  Map<String, dynamic> toJson() => compact({
        'sourceKey': sourceKey,
        'sourceName': sourceName,
        'sourceUrl': sourceUrl,
        'consultedAt': consultedAt,
      });

  final String sourceKey;
  final String sourceName;
  final String? sourceUrl;

  /// ISO 8601 date (`YYYY-MM-DD`) on which the source was consulted.
  final String? consultedAt;

  @override
  List<Object?> get props => [sourceKey, sourceName, sourceUrl, consultedAt];
}

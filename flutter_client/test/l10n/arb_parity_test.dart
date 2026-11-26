import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _load(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> _messages(Map<String, dynamic> arb) =>
    Map.fromEntries(arb.entries.where((e) => !e.key.startsWith('@')));

void main() {
  // Validates: Requirements 3.11, 21.1
  final es = _messages(_load('lib/l10n/app_es.arb'));
  final en = _messages(_load('lib/l10n/app_en.arb'));

  test('es and en ARB files have identical key sets', () {
    expect(es.keys.toSet(), en.keys.toSet());
  });

  test('all values are non-empty strings', () {
    for (final m in [es, en]) {
      for (final e in m.entries) {
        expect(e.value, isA<String>(), reason: e.key);
        expect((e.value as String).trim(), isNotEmpty, reason: e.key);
      }
    }
  });

  test('both files include appName', () {
    expect(es.containsKey('appName'), isTrue);
    expect(en.containsKey('appName'), isTrue);
  });
}

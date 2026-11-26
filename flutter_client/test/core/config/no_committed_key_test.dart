import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Requirement 2.3: no tile API key is committed to the repository.
//
// Patterns are assembled from fragments so this file never contains a
// literal match itself. Files that legitimately hold key-like fixtures for
// the secret scanner are listed in [_excluded].

const _excluded = <String>{
  'test/core/config/no_committed_key_test.dart',
  'test/tool/scan_secrets_test.dart',
};

const _scanDirs = ['lib', 'test', 'web', 'assets'];
const _scanFiles = ['pubspec.yaml'];

final _paramNames = ['[?]' 'key', '&api' '_key', '&api' 'key', '&access' '_token'];

// Parameter name, '=', then a literal value (8+ key characters) that does not
// start with a placeholder marker ({, $, %7B).
final _pattern = RegExp(
  '(?:${_paramNames.join('|')})=(?!\\{|\\\$|%7B)[A-Za-z0-9_.\\-]{8,}',
  caseSensitive: false,
);

String _rel(String path) => path.replaceAll('\\', '/');

void main() {
  test('no literal tile API key is committed', () {
    final root = Directory.current.path;
    final files = <File>[];
    for (final d in _scanDirs) {
      final dir = Directory('$root/$d');
      if (!dir.existsSync()) continue;
      for (final e in dir.listSync(recursive: true, followLinks: false)) {
        if (e is File) files.add(e);
      }
    }
    for (final f in _scanFiles) {
      final file = File('$root/$f');
      if (file.existsSync()) files.add(file);
    }

    final findings = <String>[];
    for (final file in files) {
      final rel = _rel(file.path).replaceFirst('${_rel(root)}/', '');
      if (_excluded.contains(rel)) continue;
      String content;
      try {
        content = file.readAsStringSync();
      } on FileSystemException {
        continue; // unreadable
      } on FormatException {
        continue; // binary asset
      }
      final lines = content.split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (_pattern.hasMatch(lines[i])) findings.add('$rel:${i + 1}');
      }
    }

    // Locations only: never print the matched value.
    expect(findings, isEmpty, reason: 'Literal key parameter found in: $findings');
  });
}

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Requirements 1.6, 9.25, 20.2, 20.13.
void main() {
  final script = File('tool/scan_secrets.ps1').absolute.path;

  Future<ProcessResult> scan(List<String> args) => Process.run('powershell', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script,
        ...args,
      ]);

  group('scan_secrets.ps1', () {
    test('passes on the clean repository', () async {
      final result = await scan([]);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('flags planted secrets in a temp dir and redacts them', () async {
      final dir = Directory.systemTemp.createTempSync('scan_secrets_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/a.dart').writeAsStringSync(
        "const k = 'AKIAABCDEFGHIJKLMNOP';\n"
        "const t = 'https://tiles.example.com/{z}/{x}/{y}.png?api_key=abcd1234efgh5678';\n",
      );
      final result = await scan(['-ScanPath', dir.path]);
      expect(result.exitCode, isNot(0));
      final out = result.stdout as String;
      expect(out, contains('aws-access-key-id'));
      expect(out, contains('tile-api-key-param'));
      expect(out, isNot(contains('AKIAABCDEFGHIJKLMNOP')));
    });

    test('allows the public pool and client ids', () async {
      final dir = Directory.systemTemp.createTempSync('scan_secrets_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/a.dart').writeAsStringSync(
        "const a = 'us-east-1_2qFNA7KQh';\nconst b = '7tsidvffs8jsj3r5icgqg2ktef';\n",
      );
      final result = await scan(['-ScanPath', dir.path]);
      expect(result.exitCode, 0, reason: '${result.stdout}');
    });
  });

  group('index.html base href', () {
    test('web/index.html carries the base href placeholder', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('<base href="\$FLUTTER_BASE_HREF">'));
    });

    test('build/web/index.html carries the configured base href', () {
      final built = File('build/web/index.html');
      if (!built.existsSync()) {
        markTestSkipped('build/web/index.html not present');
        return;
      }
      final html = built.readAsStringSync();
      expect(html, isNot(contains('\$FLUTTER_BASE_HREF')));
      final expected = Platform.environment['BASE_HREF'] ?? '/';
      expect(html, contains('<base href="$expected">'));
    });
  });
}

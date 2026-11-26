import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Validates: Requirements 21.3, 21.6, 21.7, 21.11
void main() {
  const name = 'Estrella de Belén';

  String read(String path) => File(path).readAsStringSync(encoding: utf8);

  test('index.html <title> is the application name', () {
    final html = read('web/index.html');
    expect(RegExp(r'<title>\s*([^<]*?)\s*</title>').firstMatch(html)?.group(1),
        name);
  });

  test('index.html apple-mobile-web-app-title is the application name', () {
    final html = read('web/index.html');
    final m = RegExp(
      r'<meta\s+name="apple-mobile-web-app-title"\s+content="([^"]*)"',
    ).firstMatch(html);
    expect(m?.group(1), name);
  });

  test('manifest.json name and short_name are the application name', () {
    final json = jsonDecode(read('web/manifest.json')) as Map<String, dynamic>;
    expect(json['name'], name);
    expect(json['short_name'], name);
  });

  test('pubspec.yaml package name is belen_star', () {
    expect(RegExp(r'^name:\s*belen_star\s*$', multiLine: true)
        .hasMatch(read('pubspec.yaml')), isTrue);
  });
}

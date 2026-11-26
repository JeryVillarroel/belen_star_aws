import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Validates: Requirement 21.12
  group('README app name', () {
    late List<String> lines;
    late String content;

    setUpAll(() {
      final file = File('README.md');
      expect(file.existsSync(), isTrue, reason: 'README.md must exist');
      content = utf8.decode(file.readAsBytesSync());
      lines = const LineSplitter().convert(content);
    });

    test('first heading contains both App_Name variants', () {
      final heading = lines.firstWhere((l) => l.startsWith('#'));
      expect(heading, contains('Estrella de Belén'));
      expect(heading, contains('Belen Star'));
    });

    test('mentions the Project_Name belen_star', () {
      expect(content, contains('belen_star'));
    });
  });
}

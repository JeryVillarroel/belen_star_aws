import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _screens = <String>[
  'lib/features/case_map/presentation/case_map_view.dart',
  'lib/features/sightings/presentation/sighting_location_picker.dart',
  'lib/features/case_form/presentation/location_picker.dart',
];

/// Returns the text inside the balanced parentheses that start at the first
/// `(` at or after [from].
String _balanced(String src, int from) {
  final open = src.indexOf('(', from);
  var depth = 0;
  for (var i = open; i < src.length; i++) {
    if (src[i] == '(') depth++;
    if (src[i] == ')') {
      depth--;
      if (depth == 0) return src.substring(open + 1, i);
    }
  }
  fail('Unbalanced parentheses');
}

/// Returns the expression of a named argument, up to the top-level comma.
String _namedArg(String args, String name) {
  final m = RegExp('\\b$name\\s*:').firstMatch(args);
  expect(m, isNotNull, reason: 'missing $name');
  var depth = 0;
  final start = m!.end;
  for (var i = start; i < args.length; i++) {
    final c = args[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c)) depth--;
    if (c == ',' && depth == 0) return args.substring(start, i).trim();
  }
  return args.substring(start).trim();
}

void main() {
  group('Map screens wiring (static)', () {
    for (final path in _screens) {
      final src = File(path).readAsStringSync();

      test('$path: every TileLayer takes urlTemplate from AppConfig', () {
        final layers = RegExp(r'TileLayer\(').allMatches(src).toList();
        expect(layers, isNotEmpty);
        for (final m in layers) {
          final args = _balanced(src, m.start);
          final expr = _namedArg(args, 'urlTemplate');
          // Req 1.8: the shared helper tileUrlFor(Brightness) replaces the
          // inline AppConfig ternary; it must itself be derived from AppConfig.
          if (RegExp(r'^tileUrlFor\(').hasMatch(expr)) {
            expect(expr, isNot(contains('http')));
            expect(
              File('lib/core/config/tile_url.dart')
                  .readAsStringSync()
                  .contains('AppConfig.tileUrl'),
              isTrue,
            );
            continue;
          }
          if (expr.contains('AppConfig.')) {
            expect(expr, isNot(contains('http')));
            continue;
          }
          // A local variable is fine if it is assigned from AppConfig.
          expect(expr, matches(RegExp(r'^[a-zA-Z_]\w*$')));
          expect(
            RegExp('(final|var)\\s+$expr\\s*=[^;]*AppConfig\\.')
                .hasMatch(src),
            isTrue,
            reason: 'urlTemplate "$expr" is not derived from AppConfig',
          );
        }
      });

      test('$path: errorTileCallback data is not logged or shown', () {
        for (final m in RegExp(r'errorTileCallback\s*:').allMatches(src)) {
          final rest = src.substring(m.end);
          final paramsEnd = rest.indexOf(')');
          final params = rest.substring(rest.indexOf('(') + 1, paramsEnd);
          final names = params
              .split(',')
              .map((p) => p.trim())
              .where((p) => p.isNotEmpty && p != '_')
              .toList();
          // Body: from the end of the parameter list to the matching close of
          // the enclosing TileLayer( ... ) is approximated by the callback's
          // braces or expression.
          final bodyStart = rest.contains('=>') &&
                  rest.indexOf('=>') < rest.indexOf('{')
              ? rest.indexOf('=>')
              : rest.indexOf('{');
          String body;
          if (rest.startsWith('=>', bodyStart)) {
            body = rest.substring(bodyStart, rest.indexOf(';', bodyStart));
          } else {
            var depth = 0;
            var end = bodyStart;
            for (var i = bodyStart; i < rest.length; i++) {
              if (rest[i] == '{') depth++;
              if (rest[i] == '}') {
                depth--;
                if (depth == 0) {
                  end = i;
                  break;
                }
              }
            }
            body = rest.substring(bodyStart, end + 1);
          }
          expect(body, isNot(matches(RegExp(r'\b(print|debugPrint|log)\s*\('))));
          expect(body, isNot(contains('Text(')));
          for (final n in names) {
            expect(body, isNot(matches(RegExp('\\b$n\\b'))),
                reason: 'callback parameter "$n" must not be used');
          }
        }
      });

      test('$path: no logging of tile URLs', () {
        final lines = src.split('\n');
        for (final l in lines) {
          if (RegExp(r'\b(print|debugPrint|log)\s*\(').hasMatch(l)) {
            expect(l, isNot(matches(RegExp(r'tileUrl|urlTemplate|template'))));
          }
        }
      });
    }
  });

  test('no file outside lib/core/config mentions the tile API key', () {
    final offenders = <String>[];
    final root = Directory('lib');
    for (final e in root.listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final p = e.path.replaceAll('\\', '/');
      if (p.contains('lib/core/config/')) continue;
      final text = e.readAsStringSync();
      if (text.contains('TILE_API_KEY') || text.contains('tileApiKey')) {
        offenders.add(p);
      }
    }
    expect(offenders, isEmpty);
  });
}

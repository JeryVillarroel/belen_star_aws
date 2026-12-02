// Static scan forbidding Brightness_Literal outside lib/core/theme/
// (Requirements 19.3, 19.14, 2.9).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One scanner finding.
class Violation {
  const Violation(this.line, this.rule, this.text);
  final int line;
  final String rule;
  final String text;

  @override
  String toString() => 'line $line [$rule]: $text';
}

final _colorRules = <String, RegExp>{
  'Color(': RegExp(r'\bColor\('),
  'Color.from*': RegExp(r'\bColor\.from(RGBO|ARGB)\b|\bfromRGBO\(|\bfromARGB\('),
  'Colors.*': RegExp(r'\bColors\.(?!transparent\b)\w+'),
  'hex literal': RegExp(r'0x[0-9A-Fa-f]{6,8}\b'),
  '#RRGGBB': RegExp(r'''['"]#[0-9A-Fa-f]{6,8}['"]'''),
  'BrandColors.': RegExp(r'\bBrandColors\.'),
};

final _brightnessRules = <String, RegExp>{
  'theme.brightness': RegExp(r'\.brightness\b|\bplatformBrightness'),
  'Brightness.dark': RegExp(r'\bBrightness\.(dark|light)\b'),
};

/// Removes `//` and `///` comments, ignoring `//` inside string literals.
String stripComments(String line) {
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
    } else if (c == "'" || c == '"') {
      quote = c;
    } else if (c == '/' && i + 1 < line.length && line[i + 1] == '/') {
      return line.substring(0, i);
    }
  }
  return line;
}

/// Allow-list. Each entry: path suffix (posix) -> rules exempted -> optional
/// line pattern restricting the exemption.
class Allow {
  const Allow(this.file, this.rules, this.reason, [this.linePattern]);
  final String file;
  final Set<String> rules;
  final String reason;
  final String? linePattern;
}

const brightnessRuleNames = {'theme.brightness', 'Brightness.dark'};

const allowList = <Allow>[
  // Logo asset choice is non-color data (Req 19.3 / design section 9).
  Allow('lib/core/branding/app_logo.dart', brightnessRuleNames,
      'Logo asset selection by brightness is data, not a color (Req 19.3).'),
  // Tile URL template choice is non-color data (Req 19.8).
  Allow('lib/core/config/tile_url.dart', brightnessRuleNames,
      'Tile URL template per brightness is data, not a color (Req 19.8).'),
  // tileUrlFor call sites (Req 19.8).
  Allow('lib/features/case_form/presentation/location_picker.dart',
      brightnessRuleNames, 'tileUrlFor call site (Req 19.8).', r'tileUrlFor'),
  Allow('lib/features/sightings/presentation/sighting_location_picker.dart',
      brightnessRuleNames, 'tileUrlFor call site (Req 19.8).', r'tileUrlFor'),
  Allow(
      'lib/features/case_map/presentation/case_map_view.dart',
      brightnessRuleNames,
      'tileUrlFor call site (Req 19.8).',
      r'tileUrlFor|final brightness = theme\.brightness;'),
  // Selected option check, not a color (Req 19.4).
  Allow('lib/features/settings/presentation/theme_switch.dart',
      brightnessRuleNames, 'Selected theme option check, not a color (Req 19.4).'),
  // Bloc constant asserted by existing tests; identical value in both
  // themes by design (Req 9.14, 13.11).
  Allow('lib/features/case_map/bloc/map_logic.dart', {'hex literal'},
      'sightingMarkerColor value is asserted by bloc tests (Req 9.14, 13.11).',
      r'sightingMarkerColor\s*='),
];

bool _allowed(String path, String rule, String line) {
  for (final a in allowList) {
    if (path.endsWith(a.file) && a.rules.contains(rule)) {
      if (a.linePattern == null || RegExp(a.linePattern!).hasMatch(line)) {
        return true;
      }
    }
  }
  return false;
}

/// Scans [source]; [path] is posix-style and used for allow-list matching.
List<Violation> scanSource(String source, {String path = 'fixture.dart'}) {
  final out = <Violation>[];
  final lines = source.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final code = stripComments(lines[i]);
    for (final rules in [_colorRules, _brightnessRules]) {
      for (final e in rules.entries) {
        if (e.value.hasMatch(code) && !_allowed(path, e.key, code)) {
          out.add(Violation(i + 1, e.key, code.trim()));
        }
      }
    }
  }
  return out;
}

void main() {
  group('scanner self-test', () {
    test('flags known literals', () {
      final v = scanSource('''
final a = Color(0xFF000000);
final b = Colors.red;
final c = BrandColors.forestGreen;
final d = theme.brightness == Brightness.dark ? x : y;
''');
      final lines = v.map((e) => e.line).toSet();
      expect(lines, {1, 2, 3, 4});
    });

    test('ignores theme-derived colors, transparent and comments', () {
      final v = scanSource('''
final a = Theme.of(context).colorScheme.primary;
final b = Colors.transparent;
// Color(0xFF000000) Colors.red in a comment
/// BrandColors.forestGreen in a doc comment
final u = 'https://example.com/{z}';
''');
      expect(v, isEmpty);
    });
  });

  test('no Brightness_Literal outside lib/core/theme/', () {
    final lib = Directory('lib');
    expect(lib.existsSync(), isTrue, reason: 'run from flutter_client');
    final found = <String>[];
    for (final f in lib.listSync(recursive: true).whereType<File>()) {
      final p = f.path.replaceAll(r'\', '/');
      if (!p.endsWith('.dart') ||
          p.endsWith('.g.dart') ||
          p.startsWith('lib/core/theme/') ||
          p.startsWith('lib/l10n/')) {
        continue;
      }
      for (final v in scanSource(f.readAsStringSync(), path: p)) {
        found.add('$p:${v.line}: ${v.rule}: ${v.text}');
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });
}

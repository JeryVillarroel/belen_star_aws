import 'package:belen_star/core/config/tile_config.dart';
import 'package:glados/glados.dart';

const _fallback = 'https://fallback.example/{z}/{x}/{y}.png';
const _urlSafe =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~';
const _hosts = ['tiles.example.com', '{s}.tiles.example.org', 'a.b.example'];
const _segments = ['v1', 'maps', 'light', 'dark', 'tiles', 'png'];
const _tokens = ['{s}', '{z}', '{x}', '{y}'];

/// A generated template plus the key to insert.
class _KeyCase {
  _KeyCase(this.template, this.key);
  final String template;
  final String key;

  @override
  String toString() => '_KeyCase(template: $template, key: $key)';
}

int _count(String s, String needle) => needle.allMatches(s).length;

/// Builds a template from a host, path segments, a random mix of
/// `{s}/{z}/{x}/{y}` and 1 to 3 `{apiKey}`.
_KeyCase _build(List<int> parts, int keyCount, List<int> keyChars) {
  final host = _hosts[(parts.isEmpty ? 0 : parts.first) % _hosts.length];
  final pieces = <String>[];
  for (final p in parts) {
    pieces.add(
      p.isEven
          ? _segments[(p ~/ 2) % _segments.length]
          : _tokens[(p ~/ 2) % _tokens.length],
    );
  }
  final n = 1 + keyCount % 3;
  for (var i = 0; i < n; i++) {
    // Spread the placeholders over the path.
    final at = pieces.isEmpty ? 0 : (i * 7 + keyCount) % (pieces.length + 1);
    pieces.insert(at, '{apiKey}');
  }
  final template = 'https://$host/${pieces.join('/')}.png?k=x';
  final key = keyChars.isEmpty
      ? 'k'
      : keyChars.map((c) => _urlSafe[c % _urlSafe.length]).join();
  return _KeyCase(template, key);
}

extension _TileAny on Any {
  Generator<_KeyCase> get keyCase => combine3(
        listWithLengthInRange(0, 10, intInRange(0, 64)),
        intInRange(0, 30),
        listWithLengthInRange(1, 40, intInRange(0, 256)),
        _build,
      );

  /// A non-empty template with no `{apiKey}`, and a key that may be empty.
  Generator<_KeyCase> get keylessCase => combine2(
        listWithLengthInRange(0, 10, intInRange(0, 64)),
        listWithLengthInRange(0, 40, intInRange(0, 256)),
        (List<int> parts, List<int> keyChars) {
          final host = _hosts[(parts.isEmpty ? 0 : parts.first) % _hosts.length];
          final pieces = parts.map((p) => p.isEven
              ? _segments[(p ~/ 2) % _segments.length]
              : _tokens[(p ~/ 2) % _tokens.length]);
          final template = 'https://$host/${pieces.join('/')}.png?k=x';
          final key = keyChars.map((c) => _urlSafe[c % _urlSafe.length]).join();
          return _KeyCase(template, key);
        },
      );
}

void main() {
  group('TileConfig.resolve examples', () {
    test('replaces a single placeholder (Req 3.1, 10.1)', () {
      expect(
        TileConfig.resolve(
          template: 'https://t.example/{z}/{x}/{y}.png?key={apiKey}',
          apiKey: 'abc',
          fallback: _fallback,
        ),
        'https://t.example/{z}/{x}/{y}.png?key=abc',
      );
    });

    test('replaces two placeholders (Req 10.1)', () {
      expect(
        TileConfig.resolve(
          template: 'https://t.example/{apiKey}/{z}/{x}/{y}.png?key={apiKey}',
          apiKey: 'abc',
          fallback: _fallback,
        ),
        'https://t.example/abc/{z}/{x}/{y}.png?key=abc',
      );
    });

    test('empty key with a placeholder template returns the fallback '
        '(Req 4.1, 10.2)', () {
      expect(
        TileConfig.resolve(
          template: 'https://t.example/{z}/{x}/{y}.png?key={apiKey}',
          apiKey: '',
          fallback: _fallback,
        ),
        _fallback,
      );
    });

    test('empty key with a keyless custom template returns the template '
        '(Req 3.2)', () {
      const template = 'https://t.example/{z}/{x}/{y}.png';
      expect(
        TileConfig.resolve(
          template: template,
          apiKey: '',
          fallback: _fallback,
        ),
        template,
      );
    });

    test('unset template with a non-empty key returns the fallback '
        '(Req 4.3)', () {
      expect(
        TileConfig.resolve(template: '', apiKey: 'abc', fallback: _fallback),
        _fallback,
      );
    });
  });

  group('TileConfig.resolve properties', () {
    // Feature: flutter-map-activation, Property 1: Key insertion
    // **Validates: Requirements 3.1, 3.4, 3.5, 10.3**
    Glados(any.keyCase, ExploreConfig(numRuns: 200)).test(
        'Feature: flutter-map-activation, Property 1: Key insertion', (c) {
      expect(c.template, contains(TileConfig.keyPlaceholder));
      expect(c.key, isNotEmpty);

      final out = TileConfig.resolve(
        template: c.template,
        apiKey: c.key,
        fallback: _fallback,
      );

      expect(out, contains(c.key));
      expect(out, isNot(contains(TileConfig.keyPlaceholder)));
      for (final t in _tokens) {
        expect(_count(out, t), _count(c.template, t), reason: t);
      }
    });

    // Feature: flutter-map-activation, Property 2: Templates without the placeholder are unchanged
    // **Validates: Requirements 3.2**
    Glados(any.keylessCase, ExploreConfig(numRuns: 200)).test(
        'Feature: flutter-map-activation, Property 2: Templates without the placeholder are unchanged',
        (c) {
      expect(c.template, isNotEmpty);
      expect(c.template, isNot(contains(TileConfig.keyPlaceholder)));

      final out = TileConfig.resolve(
        template: c.template,
        apiKey: c.key,
        fallback: _fallback,
      );

      expect(out, c.template);
    });

    // Feature: flutter-map-activation, Property 3: Empty key gives the fallback
    // **Validates: Requirements 4.1, 4.3, 4.4**
    Glados(any.keyCase, ExploreConfig(numRuns: 200)).test(
        'Feature: flutter-map-activation, Property 3: Empty key gives the fallback',
        (c) {
      expect(c.template, contains(TileConfig.keyPlaceholder));

      // Template with {apiKey} and an empty key.
      expect(
        TileConfig.resolve(
          template: c.template,
          apiKey: '',
          fallback: _fallback,
        ),
        _fallback,
      );

      // Empty template with any key.
      expect(
        TileConfig.resolve(
          template: '',
          apiKey: c.key,
          fallback: _fallback,
        ),
        _fallback,
      );
    });

    // Feature: flutter-map-activation, Property 4: Resolution is idempotent
    // **Validates: Requirements 3.5**
    void checkIdempotent(_KeyCase c, String key) {
      expect(key, isNot(contains(TileConfig.keyPlaceholder)));
      final once = TileConfig.resolve(
        template: c.template,
        apiKey: key,
        fallback: _fallback,
      );
      final twice = TileConfig.resolve(
        template: once,
        apiKey: key,
        fallback: _fallback,
      );
      expect(twice, once);
    }

    Glados(any.keyCase, ExploreConfig(numRuns: 200)).test(
        'Feature: flutter-map-activation, Property 4: Resolution is idempotent (with placeholder)',
        (c) {
      checkIdempotent(c, c.key);
      checkIdempotent(c, ''); // empty key resolves to the fallback
    });

    Glados(any.keylessCase, ExploreConfig(numRuns: 200)).test(
        'Feature: flutter-map-activation, Property 4: Resolution is idempotent (without placeholder)',
        (c) {
      checkIdempotent(c, c.key); // key may be empty
    });
  });
}

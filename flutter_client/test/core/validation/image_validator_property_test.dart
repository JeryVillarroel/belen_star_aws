import 'package:glados/glados.dart';

import 'package:belen_star/core/validation/image_validator.dart';

// Feature: flutter-web-client, Property 33: Image file validation
// **Validates: Requirements 12.1, 12.2, 12.10**

final _cfg = ExploreConfig(numRuns: 200);

const _mimes = [
  'image/jpeg',
  'image/png',
  'image/gif',
  'image/webp',
  'application/pdf',
  'text/plain',
  '',
];

extension _Gens on Any {
  Generator<String> get mime => any.choose(_mimes);
  Generator<String> get fileName => any.stringOf('abc.123_ ');
  Generator<int> get size => any.intInRange(-5, 12000000);
  Generator<int> get edgeSize =>
      any.choose([-1, 0, 1, 2, maxImageBytes - 1, maxImageBytes, maxImageBytes + 1]);
}

void main() {
  void check(String name, String mime, int size) {
    final err = validateImage(ImageFileInfo(name: name, mimeType: mime, size: size));
    final ok = (mime == 'image/jpeg' || mime == 'image/png') &&
        size >= 1 &&
        size <= maxImageBytes;
    expect(err == null, ok);
    if (err != null) expect(err.fileName, name);
  }

  Glados3(any.fileName, any.mime, any.size, _cfg)
      .test('accepts iff JPEG/PNG and 1..10 MiB; error names file', check);

  Glados3(any.fileName, any.mime, any.edgeSize, _cfg)
      .test('size boundaries', check);

  Glados(any.intInRange(0, 40), _cfg).test('secondary count > 10 rejected', (n) {
    expect(validateSecondaryCount(n) != null, n > 10);
  });
}

import 'package:belen_star/core/util/media_kind.dart';
import 'package:glados/glados.dart';

const _videoExts = ['.mp4', '.mov', '.webm', '.m4v', '.avi'];
const _otherExts = ['.jpg', '.png', '.gif', '.webp', '.mp3', '.txt', ''];

String _mixCase(String s, int seed) {
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    buf.write((seed >> (i % 30)) & 1 == 1 ? s[i].toUpperCase() : s[i]);
  }
  return buf.toString();
}

String _query(int seed, String q) => seed % 2 == 0 ? '' : '?$q=$q';

void main() {
  // Feature: followup-sighting-detail-panel, Property 15: Media classification by extension
  // **Validates: Requirements 7.3, 7.5, 7.6**
  Glados3(any.lowercaseLetters, any.positiveInt, any.letterOrDigits).test(
    'video extensions in any case, with optional query, are video',
    (name, seed, q) {
      final ext = _videoExts[seed % _videoExts.length];
      final url =
          'https://cdn.example.com/$name/file${_mixCase(ext, seed)}${_query(seed, q)}';
      expect(isVideoMedia(url), isTrue, reason: url);
    },
  );

  Glados3(any.lowercaseLetters, any.positiveInt, any.letterOrDigits).test(
    'non-video extensions, with optional query, are not video',
    (name, seed, q) {
      final ext = _otherExts[seed % _otherExts.length];
      // A video extension in the query string must not matter.
      final query = seed % 3 == 0 ? '?f=x.mp4' : _query(seed, q);
      final url =
          'https://cdn.example.com/$name/file${_mixCase(ext, seed)}$query';
      expect(isVideoMedia(url), isFalse, reason: url);
    },
  );
}

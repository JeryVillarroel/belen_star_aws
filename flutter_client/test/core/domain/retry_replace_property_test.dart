import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

const _channels = ['facebook', 'instagram', 'twitter', 'linkedin', 'tiktok'];

void main() {
  final cfg = ExploreConfig(numRuns: 200);
  // Map encoded as a list of values; null = channel absent.
  final vals = any.list(any.intInRange(-1, 5));

  // Feature: flutter-web-client, Property 38: Retry replaces only one channel
  // **Validates: Requirements 14.9**
  Glados3(vals, any.intInRange(0, _channels.length), any.intInRange(10, 20), cfg)
      .test('replacing a channel changes only that channel', (l, ci, nv) {
    final original = <String, int>{
      for (var i = 0; i < _channels.length && i < l.length; i++)
        if (l[i] >= 0) _channels[i]: l[i],
    };
    final channel = _channels[ci];
    final snapshot = Map<String, int>.of(original);
    final out = replaceChannelResult(original, channel, nv);

    expect(out[channel], nv);
    expect(original, snapshot);
    final expected = Map<String, int>.of(original)..[channel] = nv;
    expect(out, expected);
    for (final k in original.keys.where((k) => k != channel)) {
      expect(out[k], original[k]);
    }
    expect(out.length, original.containsKey(channel) ? original.length : original.length + 1);
  });
}

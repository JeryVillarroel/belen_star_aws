import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

const _names = ['facebook', 'whatsapp', 'tiktok', 'x', '', 'Facebook'];

void main() {
  final cfg = ExploreConfig(numRuns: 200);
  final names = any.list(any.intInRange(0, _names.length));

  // Feature: flutter-web-client, Property 37: Publish channel selection
  // **Validates: Requirements 14.5, 14.6**
  Glados(names, cfg).test(
      'selection valid iff 1..3 distinct elements all among known channels',
      (idx) {
    final sel = [for (final i in idx) _names[i]];
    final distinct = sel.toSet();
    final expected = sel.isNotEmpty &&
        distinct.length == sel.length &&
        distinct.length <= 3 &&
        distinct.every((c) => const {'facebook', 'whatsapp', 'tiktok'}.contains(c));
    expect(isValidChannelSelection(sel), expected);
  });
}

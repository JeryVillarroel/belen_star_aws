import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

void main() {
  final pages = any.list(any.list(any.int));
  final cfg = ExploreConfig(numRuns: 200);

  // Feature: flutter-web-client, Property 39: Pagination accumulation
  // **Validates: Requirements 15.3**
  Glados(pages, cfg).test(
      'accumulated list is the ordered concatenation; each request uses previous nextToken',
      (ps) {
    var list = const PagedList<int>();
    final expected = <int>[];
    String? prevToken;
    for (var i = 0; i < ps.length; i++) {
      // The token a load-more request would carry is the previous page's.
      expect(list.nextToken, prevToken);
      final token = i == ps.length - 1 ? null : 'tok$i';
      list = list.append(ps[i], token);
      expected.addAll(ps[i]);
      prevToken = token;
      expect(list.items, expected);
      expect(list.hasMore, token != null);
    }
    expect(list.items, ps.expand((p) => p).toList());
  });
}

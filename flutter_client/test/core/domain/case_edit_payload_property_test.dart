import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

const _excluded = ['caseId', 'ownerSub', 'status', 'media', 'publishResults'];
const _allKeys = [...caseDataKeys, ..._excluded, 'extra'];

void main() {
  // Each key is present when its mask bit is set; value is a distinct marker.
  final mask = any.list(any.bool);
  final cfg = ExploreConfig(numRuns: 200);

  // Feature: flutter-web-client, Property 31: Case edit payload
  // **Validates: Requirements 11.2**
  Glados(mask, cfg).test(
      'edit payload contains only Case_Data keys with original values',
      (bits) {
    final caseJson = <String, dynamic>{
      for (var i = 0; i < _allKeys.length; i++)
        if (i < bits.length ? bits[i] : true) _allKeys[i]: {'v': i},
    };
    final payload = caseEditPayload(caseJson);

    expect(payload.keys.every(caseDataKeys.contains), isTrue);
    for (final k in _excluded) {
      expect(payload.containsKey(k), isFalse);
    }
    for (final k in caseDataKeys) {
      expect(payload.containsKey(k), caseJson.containsKey(k));
      if (caseJson.containsKey(k)) expect(payload[k], caseJson[k]);
    }
  });
}

import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

const _statuses = ['active', 'found', 'closed', 'in_progress'];

void main() {
  final cfg = ExploreConfig(numRuns: 200);
  final statusIdx = any.intInRange(0, _statuses.length + 1);
  // Note lengths around the 1000 boundary.
  final noteLen = any.choose<int>([0, 1, 999, 1000, 1001, 1500]);

  // Feature: flutter-web-client, Property 32: Status change submit rule
  // **Validates: Requirements 11.7, 11.8**
  Glados3(statusIdx, statusIdx, noteLen, cfg).test(
      'submit enabled iff selected differs from current and note <= 1000',
      (cur, sel, len) {
    final current = _statuses[cur % _statuses.length];
    final String? selected = sel == _statuses.length ? null : _statuses[sel];
    final note = 'x' * len;

    final expected = selected != null && selected != current && len <= 1000;
    expect(
      canSubmitStatusChange(
          currentStatus: current, selectedStatus: selected, note: note),
      expected,
    );
  });
}

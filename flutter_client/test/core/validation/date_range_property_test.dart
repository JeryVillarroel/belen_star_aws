import 'package:glados/glados.dart';

import 'package:belen_star/core/validation/date_range.dart';
import 'package:belen_star/core/validation/validators.dart';

// Feature: flutter-web-client, Property 40: Statistics range validation
// **Validates: Requirements 15.7, 15.8, 15.9**

final _cfg = ExploreConfig(numRuns: 200);

final _base = DateTime.utc(2000, 1, 1);

extension _Gens on Any {
  // Day offsets within ~ 30 years of 2000-01-01.
  Generator<int> get dayOffset => any.intInRange(0, 11000);
}

DateTime _d(int offset) => DateTime.utc(2000, 1, 1 + offset);

void main() {
  Glados2(any.dayOffset, any.dayOffset, _cfg).test(
    'valid iff from <= to and span <= 92 days',
    (a, b) {
      final r = DateRange(_d(a), _d(b));
      final span = b - a;
      expect(r.isValid, span >= 0 && span <= maxRangeDays);
      if (span < 0) {
        expect(r.validate(), ValidationCode.rangeOrder);
      } else if (span > maxRangeDays) {
        expect(r.validate(), ValidationCode.rangeTooLong);
      } else {
        expect(r.validate(), isNull);
      }
    },
  );

  Glados(any.dayOffset, _cfg).test('default range ends today, spans 30 days',
      (t) {
    final today = _d(t);
    final r = DateRange.defaultRange(today);
    expect(r.to, today);
    expect(r.spanDays, 30);
    expect(r.isValid, isTrue);
  });

  Glados(any.dayOffset, _cfg).test('format then parse round-trips', (t) {
    final d = _d(t);
    final s = formatDate(d);
    expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s), isTrue);
    expect(parseDate(s), d);
  });

  test('base sanity', () {
    expect(parseDate('2025-02-30'), isNull);
    expect(formatDate(_base), '2000-01-01');
  });
}

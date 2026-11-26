import 'validators.dart';

/// Maximum span of a statistics range, in days (`to - from`).
const int maxRangeDays = 92;

/// Default span of the statistics range, in days.
const int defaultRangeDays = 30;

/// Calendar date (no time, no zone), stored as a UTC midnight [DateTime].
DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Formats a date as `YYYY-MM-DD`.
String formatDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

final RegExp _dateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Parses `YYYY-MM-DD` into a UTC-midnight date. Returns null for any other
/// shape or for a date that does not exist (for example 2025-02-30).
DateTime? parseDate(String? s) {
  if (s == null) return null;
  final m = _dateRe.firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final dt = DateTime.utc(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

/// Inclusive statistics date range.
class DateRange {
  DateRange(DateTime from, DateTime to)
      : from = dateOnly(from),
        to = dateOnly(to);

  final DateTime from;
  final DateTime to;

  /// Days between [from] and [to].
  int get spanDays => to.difference(from).inDays;

  /// Default range: ends [today] and spans 30 days.
  factory DateRange.defaultRange(DateTime today) {
    final t = dateOnly(today);
    return DateRange(t.subtract(const Duration(days: defaultRangeDays)), t);
  }

  /// Null when valid; otherwise [ValidationCode.rangeOrder] when `from` is
  /// after `to`, or [ValidationCode.rangeTooLong] when longer than 92 days.
  String? validate() {
    if (from.isAfter(to)) return ValidationCode.rangeOrder;
    if (spanDays > maxRangeDays) return ValidationCode.rangeTooLong;
    return null;
  }

  bool get isValid => validate() == null;

  String get fromParam => formatDate(from);
  String get toParam => formatDate(to);

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// Remaining whole seconds until [availableAt], never negative (Req 6.3, 6.4,
/// 10.5). Partial seconds round up so the value is 0 only when resend is
/// allowed.
int resendRemainingSeconds(DateTime now, DateTime availableAt) {
  final int ms = availableAt.difference(now).inMilliseconds;
  if (ms <= 0) return 0;
  return (ms + 999) ~/ 1000;
}

/// The resend action is enabled iff [now] is at or after [availableAt].
bool canResend(DateTime now, DateTime availableAt) =>
    !now.isBefore(availableAt);

/// Carousel index after one timer tick (Req 8.8). The index stays in
/// `[0, count)`, advances by one modulo [count] unless [paused].
int nextCarouselIndex(int current, int count, {required bool paused}) {
  if (count <= 0) return 0;
  final int safe = ((current % count) + count) % count;
  if (paused) return safe;
  return (safe + 1) % count;
}

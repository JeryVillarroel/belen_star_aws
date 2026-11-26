/// Pure decision helper for the Portal carousel Auto_Advance guardrails.
/// No Flutter imports; testable with plain Dart tests.
class AutoAdvanceController {
  const AutoAdvanceController({
    required this.itemCount,
    required this.reduceMotion,
    required this.hovering,
    required this.focused,
    required this.dragging,
  });

  final int itemCount;
  final bool reduceMotion;
  final bool hovering;
  final bool focused;
  final bool dragging;

  /// True only with two or more items and no active pause condition
  /// (reduced motion, hover, keyboard focus, or dragging).
  bool get shouldAdvance =>
      itemCount >= 2 && !reduceMotion && !hovering && !focused && !dragging;
}

/// Viewport width thresholds (Req 3.1 to 3.3).
enum Breakpoint {
  /// Below 600 px.
  compact,

  /// 600 to 1023 px.
  medium,

  /// 1024 px or more.
  expanded;

  static const double mediumMin = 600;
  static const double expandedMin = 1024;

  /// Maximum width of the content area (Req 3.3).
  static const double maxContentWidth = 1280;

  /// Pure mapping from viewport width to breakpoint.
  static Breakpoint of(double width) {
    if (width >= expandedMin) return Breakpoint.expanded;
    if (width >= mediumMin) return Breakpoint.medium;
    return Breakpoint.compact;
  }

  /// Maximum number of content columns: 1, 2 or 3.
  int get columns => switch (this) {
        Breakpoint.compact => 1,
        Breakpoint.medium => 2,
        Breakpoint.expanded => 3,
      };

  /// The Case_Map goes beside the list only at the expanded breakpoint
  /// (Req 9.27).
  bool get mapBesideList => this == Breakpoint.expanded;
}

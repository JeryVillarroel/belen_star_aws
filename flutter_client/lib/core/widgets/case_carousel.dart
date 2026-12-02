import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/util/auto_advance_controller.dart';

/// Fixed height of the carousel (Req 9.3).
const double kPortalCarouselHeight = 480;

/// Interval between automatic carousel advances (Req 3.1).
const Duration kPortalAutoAdvanceInterval = Duration(seconds: 5);

/// Item and shrink extents for a carousel [width] (Req 9.1, 9.2, 8.4).
({double itemExtent, double shrinkExtent}) portalCarouselExtents(
  double width, {
  required bool reduced,
}) {
  final bool compact = Breakpoint.of(width) == Breakpoint.compact;
  final double item = compact ? width * 0.85 : width / 2 - 12;
  final double shrink = reduced ? item : item * (compact ? 0.6 : 0.7);
  return (itemExtent: item, shrinkExtent: shrink);
}

/// Generic horizontal Material 3 carousel with one item per element of
/// [items], in the given order.
///
/// Auto_Advance moves one item every [kPortalAutoAdvanceInterval] and loops
/// to the first item after the last. It pauses while reduced motion is on,
/// the pointer hovers, focus is inside the carousel, or the user is dragging.
class CaseCarousel<T> extends StatefulWidget {
  const CaseCarousel({
    super.key,
    required this.items,
    required this.itemBuilder,
    required this.onSelect,
    required this.semanticLabel,
    this.carouselKey,
    this.enableSplash = true,
  });

  /// False lets interactive children (buttons) receive taps: the default
  /// splash layer of `CarouselView` sits above the item and swallows them.
  final bool enableSplash;

  final List<T> items;

  /// Builds one item; `photoWidth` is the fixed width of the photo box.
  final Widget Function(BuildContext context, T item, double photoWidth)
  itemBuilder;
  final ValueChanged<T> onSelect;
  final String semanticLabel;

  /// Key given to the inner `CarouselView`.
  final Key? carouselKey;

  @override
  State<CaseCarousel<T>> createState() => _CaseCarouselState<T>();
}

class _CaseCarouselState<T> extends State<CaseCarousel<T>> {
  final CarouselController _controller = CarouselController();
  Timer? _timer;
  bool _hovering = false;
  bool _focused = false;
  bool _dragging = false;
  double _itemExtent = 0;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(kPortalAutoAdvanceInterval, (_) => _advance());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _controller.dispose();
    super.dispose();
  }

  void _advance() {
    if (!mounted || !_controller.hasClients || _itemExtent <= 0) return;
    final int n = widget.items.length;
    final AutoAdvanceController guard = AutoAdvanceController(
      itemCount: n,
      reduceMotion: reduceMotion(context),
      hovering: _hovering,
      focused: _focused,
      dragging: _dragging,
    );
    if (!guard.shouldAdvance) return;
    // Track the item index: the last items cannot reach the start edge, so
    // the scroll offset alone cannot tell which item is current.
    _current = (_current.clamp(0, n - 1) + 1) % n;
    _controller.animateToItem(
      _current,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _dragging = true;
    } else if (notification is ScrollEndNotification) {
      if (_dragging && _itemExtent > 0) {
        // Resync the index with where the user left the carousel.
        _current = (notification.metrics.pixels / _itemExtent).round();
      }
      _dragging = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = reduceMotion(context);
    final List<T> items = widget.items;
    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: SizedBox(
        height: kPortalCarouselHeight,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final extents = portalCarouselExtents(
              constraints.maxWidth,
              reduced: reduced,
            );
            _itemExtent = extents.itemExtent;
            return MouseRegion(
              onEnter: (_) => _hovering = true,
              onExit: (_) => _hovering = false,
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (bool f) => _focused = f,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: <PointerDeviceKind>{
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                        PointerDeviceKind.stylus,
                      },
                    ),
                    child: CarouselView(
                      key: widget.carouselKey,
                      controller: _controller,
                      itemExtent: extents.itemExtent,
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppTokens.radius12,
                      ),
                      backgroundColor: Colors.transparent,
                      shrinkExtent: extents.shrinkExtent,
                      enableSplash: widget.enableSplash,
                      onTap: (int i) => widget.onSelect(items[i]),
                      children: <Widget>[
                        for (final T c in items)
                          widget.itemBuilder(context, c, extents.itemExtent),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

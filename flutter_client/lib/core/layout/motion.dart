import 'package:flutter/material.dart';

/// True when the platform or browser reports reduced motion (Req 3.9).
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Page transition duration, within 200 to 400 ms (Req 3.6).
const Duration kPageTransitionDuration = Duration(milliseconds: 300);

/// Item animation duration and per-item delay for staggered lists (Req 3.7).
const Duration kStaggerItemDuration = Duration(milliseconds: 300);
const Duration kStaggerStep = Duration(milliseconds: 50);

/// Largest delay so that delay + item duration never exceeds 600 ms.
const Duration kStaggerMaxDelay = Duration(milliseconds: 300);

/// Delay of the item at [index], capped so the total stays at most 600 ms.
Duration staggerDelay(int index) {
  final ms = index <= 0 ? 0 : index * kStaggerStep.inMilliseconds;
  return Duration(
    milliseconds: ms > kStaggerMaxDelay.inMilliseconds
        ? kStaggerMaxDelay.inMilliseconds
        : ms,
  );
}

/// Fade and slide transition for route changes. Use with
/// `CustomTransitionPage` or [AppPageTransitionsBuilder].
Widget appPageTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (reduceMotion(context)) return child;
  final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.03),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    ),
  );
}

/// Plug into `ThemeData.pageTransitionsTheme` for all platforms.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return appPageTransition(context, animation, secondaryAnimation, child);
  }
}

/// Fades and slides [child] in once when first built, delayed by [index].
class StaggeredItem extends StatefulWidget {
  const StaggeredItem({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _anim;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final delay = staggerDelay(widget.index);
    final total = delay + kStaggerItemDuration;
    _controller = AnimationController(vsync: this, duration: total);
    _anim = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(_anim),
        child: widget.child,
      ),
    );
  }
}

/// Wraps each item of [children] in a [StaggeredItem].
List<Widget> staggered(List<Widget> children) => [
  for (var i = 0; i < children.length; i++)
    StaggeredItem(index: i, child: children[i]),
];

/// Animated placeholder block shown while data loads (Req 3.8).
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  final double? width;
  final double height;
  final BorderRadius borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = reduceMotion(context);
    if (reduce) {
      _controller.stop();
      _started = false;
    } else if (!_started) {
      _started = true;
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.surfaceContainerHighest;
    final highlight = scheme.surfaceContainerHigh;
    return Semantics(
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(base, highlight, _controller.value),
            borderRadius: widget.borderRadius,
          ),
        ),
      ),
    );
  }
}

/// Skeleton list of [count] card-like rows.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 3, this.itemHeight = 96});

  final int count;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SkeletonBox(
              height: itemHeight,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
          ),
      ],
    );
  }
}

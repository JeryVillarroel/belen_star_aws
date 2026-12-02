import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// [AppTokens] of [context], or the ones matching its brightness when the
/// theme registers none.
AppTokens appTokensOf(BuildContext context) {
  final theme = Theme.of(context);
  return theme.extension<AppTokens>() ??
      (theme.brightness == Brightness.dark
          ? AppTokens.dark()
          : AppTokens.light());
}

/// Guarantees an [AppTokens] extension in the subtree.
///
/// The app theme always registers [AppTokens]. A host with a plain
/// [ThemeData] (for example an isolated widget) gets the tokens matching its
/// brightness, so token based widgets never fail on a missing extension.
class EnsureAppTokens extends StatelessWidget {
  const EnsureAppTokens({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.extension<AppTokens>() != null) return child;
    final tokens = theme.brightness == Brightness.dark
        ? AppTokens.dark()
        : AppTokens.light();
    return Theme(
      data: theme.copyWith(extensions: [...theme.extensions.values, tokens]),
      child: child,
    );
  }
}

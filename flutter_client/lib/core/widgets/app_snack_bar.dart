import 'package:flutter/material.dart';

/// Duration of non-blocking feedback notices (Req 13.4: 3 to 5 seconds).
const Duration kFeedbackDuration = Duration(seconds: 4);

/// Builds a theme-styled [SnackBar] whose text is announced as a live region.
/// Colors and shape come from `SnackBarThemeData`.
SnackBar buildFeedbackSnackBar(String message) => SnackBar(
  content: Semantics(liveRegion: true, child: Text(message)),
  duration: kFeedbackDuration,
);

/// Shows [message] as a transient, non-blocking notice on [messenger],
/// replacing any notice currently displayed.
void showFeedbackSnackBar(ScaffoldMessengerState? messenger, String message) {
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(buildFeedbackSnackBar(message));
}

import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import 'browser_metadata.dart';

/// Place in `MaterialApp.builder` (below Localizations). Applies the localized
/// application name to browser metadata after the first frame and after every
/// locale change (Req 21.5, 21.8).
class AppNameSync extends StatefulWidget {
  AppNameSync({super.key, required this.child, BrowserMetadata? metadata})
      : metadata = metadata ?? BrowserMetadata();

  final Widget child;
  final BrowserMetadata metadata;

  @override
  State<AppNameSync> createState() => _AppNameSyncState();
}

class _AppNameSyncState extends State<AppNameSync> {
  String? _applied;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final name = AppLocalizations.of(context)?.appName;
    if (name == null || name == _applied) return;
    _applied = name;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.metadata.apply(name);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';

/// Value for `MaterialApp.router(onGenerateTitle: appTitleGenerator)`.
/// Returns the localized application name; never use a static `title`.
String appTitleGenerator(BuildContext context) =>
    AppLocalizations.of(context)!.appName;

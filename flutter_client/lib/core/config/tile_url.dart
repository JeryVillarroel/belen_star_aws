import 'package:flutter/widgets.dart' show Brightness;

import 'app_config.dart';

/// Returns the map tile URL template for [brightness] (Requirements 19.8,
/// 19.9, 8.16).
///
/// Dark uses [AppConfig.tileUrlDark]; any other brightness uses
/// [AppConfig.tileUrlLight]. Both values are already resolved through
/// `TileConfig` (the dark fallback is `dark_all`). Pure: no I/O.
String tileUrlFor(Brightness brightness) => brightness == Brightness.dark
    ? AppConfig.tileUrlDark
    : AppConfig.tileUrlLight;

import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/storage/key_value_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // `--dart-define=URL_STRATEGY=hash` serves deep links without server rewrites
  // (Req 3.10, 20.4); the default is path URLs.
  if (AppConfig.urlStrategy == 'hash') {
    setUrlStrategy(const HashUrlStrategy());
  } else {
    usePathUrlStrategy();
  }
  final store = await SharedPreferencesKeyValueStore.create();
  runApp(App(dependencies: AppDependencies.create(store: store)));
}

import 'browser_metadata_stub.dart'
    if (dart.library.js_interop) 'browser_metadata_web.dart';

/// Updates browser-level metadata (tab title, manifest, iOS web app title)
/// with the localized application name. No-op outside the web.
abstract class BrowserMetadata {
  factory BrowserMetadata() => createBrowserMetadata();

  /// Idempotent. Never throws.
  void apply(String appName);
}

/// Test double that records every [apply] call.
class FakeBrowserMetadata implements BrowserMetadata {
  final List<String> calls = <String>[];

  String? get last => calls.isEmpty ? null : calls.last;

  @override
  void apply(String appName) => calls.add(appName);
}

import 'browser_metadata.dart';

BrowserMetadata createBrowserMetadata() => _NoopBrowserMetadata();

class _NoopBrowserMetadata implements BrowserMetadata {
  @override
  void apply(String appName) {}
}

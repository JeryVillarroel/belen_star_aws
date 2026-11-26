import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'browser_metadata.dart';

BrowserMetadata createBrowserMetadata() => _WebBrowserMetadata();

class _WebBrowserMetadata implements BrowserMetadata {
  Map<String, dynamic>? _manifest;
  String? _blobUrl;
  int _generation = 0;

  @override
  void apply(String appName) {
    try {
      web.document.title = appName;
      _setAppleTitle(appName);
    } catch (_) {
      // Keep static defaults.
    }
    _applyManifest(appName, ++_generation);
  }

  void _setAppleTitle(String appName) {
    final web.Element? meta = web.document.querySelector(
      'meta[name="apple-mobile-web-app-title"]',
    );
    if (meta != null) {
      meta.setAttribute('content', appName);
    }
  }

  Future<void> _applyManifest(String appName, int generation) async {
    try {
      final web.HTMLLinkElement? link =
          web.document.querySelector('link[rel="manifest"]')
              as web.HTMLLinkElement?;
      if (link == null) return;
      final Map<String, dynamic> base = _manifest ??= await _fetchManifest(
        link.href,
      );
      // A newer apply call supersedes this one.
      if (generation != _generation) return;
      final Map<String, dynamic> manifest = <String, dynamic>{
        ...base,
        'name': appName,
        'short_name': appName,
      };
      final web.Blob blob = web.Blob(
        <JSAny>[jsonEncode(manifest).toJS].toJS,
        web.BlobPropertyBag(type: 'application/manifest+json'),
      );
      final String newUrl = web.URL.createObjectURL(blob);
      final String? previous = _blobUrl;
      _blobUrl = newUrl;
      link.href = newUrl;
      if (previous != null) {
        web.URL.revokeObjectURL(previous);
      }
    } catch (_) {
      // Ignore: static manifest stays in place (Req 21.8).
    }
  }

  Future<Map<String, dynamic>> _fetchManifest(String href) async {
    final web.Response response = await web.window.fetch(href.toJS).toDart;
    final JSString text = await response.text().toDart;
    return Map<String, dynamic>.from(jsonDecode(text.toDart) as Map);
  }
}

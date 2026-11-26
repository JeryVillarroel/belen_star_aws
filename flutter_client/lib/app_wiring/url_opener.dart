import 'url_opener_stub.dart'
    if (dart.library.js_interop) 'url_opener_web.dart';

/// Opens [url] in a new browser tab (no-op outside the web).
void openExternalUrl(String url) => openUrlImpl(url);

/// Starts a phone call through a 	el: link (no-op outside the web).
/// Independent of [openExternalUrl], which stays https-only.
void openPhoneLink(String phone) => openPhoneImpl(phone);

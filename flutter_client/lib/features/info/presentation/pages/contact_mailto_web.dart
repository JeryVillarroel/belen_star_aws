import 'package:web/web.dart' as web;

/// Opens a `mailto:` URI in the user's mail client.
void openMailtoImpl(Uri uri) {
  if (uri.scheme != 'mailto') return;
  web.window.open(uri.toString(), '_self');
}

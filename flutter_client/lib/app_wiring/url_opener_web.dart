import 'package:web/web.dart' as web;

void openUrlImpl(String url) {
  final Uri? uri = Uri.tryParse(url);
  // Only HTTPS links (presigned poster and report URLs) are opened.
  if (uri == null || uri.scheme != 'https') return;
  web.window.open(url, '_blank', 'noopener,noreferrer');
}

void openPhoneImpl(String phone) {
  // Keep only characters valid in a tel: URI; ignore anything else.
  final String clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (clean.isEmpty) return;
  web.window.location.href = 'tel:$clean';
}

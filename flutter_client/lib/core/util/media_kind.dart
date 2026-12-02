/// True when [url]'s path (ignoring query string and letter case) ends with
/// a known video extension (Req 7.6).
bool isVideoMedia(String url) {
  final path = Uri.tryParse(url)?.path ?? url;
  final lower = path.toLowerCase();
  const videoExtensions = ['.mp4', '.mov', '.webm', '.m4v', '.avi'];
  return videoExtensions.any(lower.endsWith);
}

// Marker summary text and sighting media status labels
// (Req 9.16, 13.9, 13.10).

const int markerSummaryMaxChars = 140;
const String scoreNotAvailableLabel = 'Puntaje no disponible';

/// Truncates [description] to at most 140 characters (a prefix of the
/// original). Does not split a surrogate pair.
String truncateDescription(
  String? description, {
  int max = markerSummaryMaxChars,
}) {
  final String text = description ?? '';
  if (text.length <= max) return text;
  int end = max;
  final int last = text.codeUnitAt(end - 1);
  if (last >= 0xD800 && last <= 0xDBFF) end -= 1;
  return text.substring(0, end);
}

/// Label for a match score; the numeric value appears verbatim.
String scoreLabel(num? score) =>
    score == null ? scoreNotAvailableLabel : 'Coincidencia: $score';

/// Summary text shown in a marker popup: truncated description and score.
String markerSummaryText(String? description, num? score) {
  final String desc = truncateDescription(description);
  final String label = scoreLabel(score);
  return desc.isEmpty ? label : '$desc\n$label';
}

/// Explanation for a sighting media analysis status. Always non-empty.
String sightingMediaStatusLabel(String? status) {
  switch (status) {
    case 'VIDEO_PENDIENTE_REVISION_MANUAL':
      return 'Video pendiente de revisión manual';
    case 'SIN_ROSTRO_DETECTADO':
      return 'No se detectó un rostro en la imagen';
    case 'CASO_SIN_FOTO_PRINCIPAL':
      return 'El caso no tiene foto principal para comparar';
    case 'ERROR_ANALISIS':
      return 'Ocurrió un error al analizar el archivo';
    default:
      return 'Estado del archivo: ${(status == null || status.isEmpty) ? 'desconocido' : status}';
  }
}

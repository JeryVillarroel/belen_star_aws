/// Masks a phone number for display and logs (Req 4.10, 17.4).
///
/// Keeps the leading `+` and the last four digits and replaces every other
/// digit with `*`. Numbers with four digits or fewer are fully masked.
String maskPhone(String? phone) {
  if (phone == null || phone.isEmpty) return '';
  final int total = RegExp(r'\d').allMatches(phone).length;
  final int keepFrom = total > 4 ? total - 4 : total;
  int seen = 0;
  final StringBuffer out = StringBuffer();
  for (final int unit in phone.runes) {
    final String ch = String.fromCharCode(unit);
    if (RegExp(r'\d').hasMatch(ch)) {
      out.write(seen >= keepFrom ? ch : '*');
      seen++;
    } else {
      out.write(ch);
    }
  }
  return out.toString();
}

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:glados/glados.dart';

Map<String, String> _byName(List<Map<String, String>> attrs) =>
    {for (final a in attrs) a['Name']!: a['Value']!};

void main() {
  final text = any.letterOrDigits;
  final doc = any.choose<String?>([null, '', '   ', ' 123 ', 'ABC-1', '\t']);
  final docOrText = any.either(doc, any.letterOrDigits);

  // Feature: flutter-web-client, Property 11: Sign-up attribute mapping
  // **Validates: Requirements 5.3**
  Glados2(any.combine5(text, text, text, text, text, (a, b, c, d, e) => [a, b, c, d, e]),
          docOrText,
          ExploreConfig(numRuns: 200))
      .test('attributes carry form values; custom:document iff non-empty',
          (f, document) {
    final String? d = document;
    final attrs = CognitoClient.signUpAttributes(SignUpData(
      fullName: f[0],
      email: f[1],
      phone: f[2],
      country: f[3],
      profile: f[4],
      document: d,
    ));
    final m = _byName(attrs);
    expect(m['name'], f[0]);
    expect(m['email'], f[1]);
    expect(m['phone_number'], f[2]);
    expect(m['custom:country'], f[3]);
    expect(m['custom:profile'], f[4]);
    final trimmed = d?.trim() ?? '';
    expect(m.containsKey('custom:document'), trimmed.isNotEmpty);
    if (trimmed.isNotEmpty) expect(m['custom:document'], trimmed);
    expect(attrs.length, trimmed.isNotEmpty ? 6 : 5);
  });
}

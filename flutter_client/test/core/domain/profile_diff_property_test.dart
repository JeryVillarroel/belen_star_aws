import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

const _values = ['', 'a', 'Ana', '+593', 'EC', '123'];

Map<String, dynamic> _profile(List<int> idx) => {
      for (var i = 0; i < editableProfileFields.length; i++)
        editableProfileFields[i]: _values[idx[i]],
      'email': 'e${idx.last}@x.com',
      'userId': 'u1',
    };

void main() {
  final idxList = any.list(any.intInRange(0, _values.length));
  final cfg = ExploreConfig(numRuns: 200);

  List<int> four(List<int> l) =>
      [for (var i = 0; i < 4; i++) i < l.length ? l[i] : 0];

  // Feature: flutter-web-client, Property 15: Profile update sends only changed fields
  // **Validates: Requirements 7.2, 10.9**
  Glados2(idxList, idxList, cfg).test(
      'payload holds exactly the changed editable fields; applying it yields edited',
      (a, b) {
    final original = _profile(four(a));
    final edited = _profile(four(b));
    final payload = profileDiffPayload(original, edited);

    for (final k in editableProfileFields) {
      expect(payload.containsKey(k), original[k] != edited[k]);
      if (payload.containsKey(k)) expect(payload[k], edited[k]);
    }
    expect(payload.keys.every(editableProfileFields.contains), isTrue);

    final applied = {...original, ...payload};
    for (final k in editableProfileFields) {
      expect(applied[k], edited[k]);
    }
    expect(profileDiffPayload(original, original), isEmpty);
  });

  // Feature: flutter-web-client, Property 15: Profile update sends only changed fields
  // **Validates: Requirements 7.2, 10.9**
  Glados(idxList, cfg).test('contactPrefill copies name, phone, email', (a) {
    final p = _profile(four(a));
    expect(contactPrefill(p), {
      'fullName': p['fullName'],
      'phone': p['phone'],
      'email': p['email'],
    });
  });
}

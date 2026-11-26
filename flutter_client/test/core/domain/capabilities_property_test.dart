import 'package:glados/glados.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';

const _statuses = [
  'ACTIVO',
  'EN_INVESTIGACION',
  'ENCONTRADO',
  'CERRADO',
  'ARCHIVADO',
  '',
];
const _results = [null, 'failed', 'sent', 'pending', 'FAILED'];

final _cfg = ExploreConfig(numRuns: 300);

Set<ProfileGroup> _groups(int mask) => {
      for (var i = 0; i < ProfileGroup.values.length; i++)
        if (mask & (1 << i) != 0) ProfileGroup.values[i],
    };

void main() {
  // Feature: flutter-web-client, Property 5: Case capabilities follow ownership, role, and status
  // **Validates: Requirements 9.6, 9.10, 10.1, 10.2, 11.1, 11.5, 11.9, 14.1, 14.2, 14.5, 14.8, 14.11**
  Glados3(
    any.intInRange(0, 16), // group mask
    any.intInRange(0, 3 * 2 * _statuses.length), // sub kind, verified, status
    any.intInRange(0, _results.length),
    _cfg,
  ).test('capabilities equal their rules', (gMask, combo, rIdx) {
    final groups = _groups(gMask);
    final subKind = combo % 3; // 0 owner, 1 other, 2 empty (also empty owner)
    final verified = (combo ~/ 3) % 2 == 1;
    final status = _statuses[combo ~/ 6];
    final viewerSub = subKind == 0
        ? 'owner-sub'
        : subKind == 1
            ? 'other-sub'
            : '';
    final ownerSub = subKind == 2 ? '' : 'owner-sub';
    final viewer = Viewer(
      sub: viewerSub,
      groups: groups,
      whatsappVerified: verified,
    );

    final owner = viewerSub.isNotEmpty && viewerSub == ownerSub;
    final staff = groups.contains(ProfileGroup.administrador) ||
        groups.contains(ProfileGroup.policia);
    final open = status == 'ACTIVO' || status == 'EN_INVESTIGACION';

    final c = CaseCapabilities.derive(viewer, ownerSub: ownerSub, status: status);

    expect(c.isOwner, owner);
    expect(c.showMap, staff || owner);
    expect(c.canPosterReport, staff || owner);
    expect(c.canChangeStatus, staff || owner);
    expect(c.canUpload, staff || owner);
    expect(c.showPublishResults, owner);
    expect(c.canEdit, owner && open);
    expect(c.canPublish, owner && open);
    expect(c.canRetry(_results[rIdx]), owner && _results[rIdx] == 'failed');

    final create = groups.contains(ProfileGroup.denunciante) && verified;
    expect(canCreateCase(viewer), create);

    if (staff && !owner) {
      expect(c.canEdit, isFalse);
      expect(c.canPublish, isFalse);
      expect(c.canRetry('failed'), isFalse);
    }
    final onlyStaffOrReportador =
        !groups.contains(ProfileGroup.denunciante);
    if (onlyStaffOrReportador) expect(canCreateCase(viewer), isFalse);
  });
}

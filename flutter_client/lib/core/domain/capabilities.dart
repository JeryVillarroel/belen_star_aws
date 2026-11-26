import 'package:belen_star/core/domain/profile_group.dart';

const _editableStatuses = {'ACTIVO', 'EN_INVESTIGACION'};

/// Whether the viewer may create a case: Denunciante with verified WhatsApp.
/// Staff-only or Reportador-only viewers never get it.
bool canCreateCase(Viewer v) =>
    v.groups.contains(ProfileGroup.denunciante) && v.whatsappVerified;

/// Actions available to a viewer on one case. Pure; the server stays authoritative.
class CaseCapabilities {
  const CaseCapabilities({
    required this.showMap,
    required this.showPublishResults,
    required this.canEdit,
    required this.canChangeStatus,
    required this.canPublish,
    required this.canPosterReport,
    required this.canUpload,
    required this.isOwner,
  });

  final bool showMap;
  final bool showPublishResults;
  final bool canEdit;
  final bool canChangeStatus;
  final bool canPublish;
  final bool canPosterReport;
  final bool canUpload;
  final bool isOwner;

  factory CaseCapabilities.derive(
    Viewer viewer, {
    required String ownerSub,
    required String status,
  }) {
    final owner = viewer.sub.isNotEmpty && viewer.sub == ownerSub;
    final staff = viewer.isStaff;
    final staffOrOwner = staff || owner;
    final open = _editableStatuses.contains(status);
    return CaseCapabilities(
      isOwner: owner,
      showMap: staffOrOwner,
      showPublishResults: owner,
      canEdit: owner && open,
      canChangeStatus: staffOrOwner,
      canPublish: owner && open,
      canPosterReport: staffOrOwner,
      canUpload: staffOrOwner,
    );
  }

  /// Retry is allowed to the owner for a channel result whose status is `failed`.
  bool canRetry(String? resultStatus) => isOwner && resultStatus == 'failed';
}

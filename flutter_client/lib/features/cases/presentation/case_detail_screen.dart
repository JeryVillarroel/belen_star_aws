import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/app_snack_bar.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/photo_frame.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_edit_screen.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/features/cases/presentation/status_change_dialog.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Builds the Case_Map for the follow-up section. Task 14.8 provides it.
/// Called only when the viewer may see the map (staff or owner, Req 9.10).
typedef CaseMapSlotBuilder = Widget Function(
  BuildContext context,
  CaseRecord record,
  CaseCapabilities capabilities,
);

/// Case detail with sections, history, edit and status actions
/// (Req 9.4 to 9.9, 11). Creates its own [CaseDetailBloc] from the
/// [CasesRepository] in context.
class CaseDetailScreen extends StatelessWidget {
  const CaseDetailScreen({
    super.key,
    required this.caseId,
    required this.viewer,
    required this.onBackToList,
    this.mapSlotBuilder,
    this.onOpenFollowUp,
    this.onOpenMedia,
    this.publishSlotBuilder,
    this.showHistoryOnOpen = false,
  });

  final String caseId;
  final Viewer viewer;
  final VoidCallback onBackToList;

  /// Slot for the Case_Map on the follow-up screen (task 14.8).
  final CaseMapSlotBuilder? mapSlotBuilder;

  /// Opens the follow-up (Case_Map) route; wired in route_builders (Req 20.13).
  final void Function(String caseId)? onOpenFollowUp;

  /// Opens the media route; wired in route_builders (Req 20.14).
  final void Function(String caseId)? onOpenMedia;

  /// Builds the publish controls for the Publish section (Req 20.16).
  final CaseMapSlotBuilder? publishSlotBuilder;

  /// Loads and shows the history right away (history route).
  final bool showHistoryOnOpen;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (c) {
      final bloc = CaseDetailBloc(c.read<CasesRepository>(), viewer)
        ..add(CaseDetailOpened(caseId));
      if (showHistoryOnOpen) bloc.add(const CaseHistoryOpened());
      return bloc;
    },
    child: CaseDetailView(
      onBackToList: onBackToList,
      mapSlotBuilder: mapSlotBuilder,
      onOpenFollowUp: onOpenFollowUp,
      onOpenMedia: onOpenMedia,
      publishSlotBuilder: publishSlotBuilder,
      showHistoryOnOpen: showHistoryOnOpen,
    ),
  );
}

class CaseDetailView extends StatefulWidget {
  const CaseDetailView({
    super.key,
    required this.onBackToList,
    this.mapSlotBuilder,
    this.onOpenFollowUp,
    this.onOpenMedia,
    this.publishSlotBuilder,
    this.showHistoryOnOpen = false,
  });

  final VoidCallback onBackToList;
  final CaseMapSlotBuilder? mapSlotBuilder;
  final void Function(String caseId)? onOpenFollowUp;
  final void Function(String caseId)? onOpenMedia;
  final CaseMapSlotBuilder? publishSlotBuilder;
  final bool showHistoryOnOpen;

  @override
  State<CaseDetailView> createState() => _CaseDetailViewState();
}

class _CaseDetailViewState extends State<CaseDetailView> {
  late bool _historyVisible = widget.showHistoryOnOpen;

  void _toggleHistory(BuildContext context) {
    setState(() => _historyVisible = !_historyVisible);
    if (_historyVisible) {
      context.read<CaseDetailBloc>().add(const CaseHistoryOpened());
    }
  }

  Future<void> _changeStatus(BuildContext context, CaseRecord r) async {
    final bloc = context.read<CaseDetailBloc>();
    final choice = await showStatusChangeDialog(
      context,
      currentStatus: r.status,
    );
    if (choice != null) {
      bloc.add(CaseStatusChanged(choice.status, choice.note));
    }
  }

  void _edit(BuildContext context, CaseRecord r) {
    final bloc = context.read<CaseDetailBloc>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: CaseEditScreen(record: r),
        ),
      ),
    );
  }

  String _noticeText(AppLocalizations l10n, CaseDetailNotice n) => switch (n) {
    CaseDetailNotice.statusUpdated => l10n.casesStatusUpdated,
    CaseDetailNotice.statusConflict => l10n.casesStatusConflict,
    CaseDetailNotice.edited => l10n.casesEditSaved,
    CaseDetailNotice.editConflict => l10n.casesEditConflict,
    CaseDetailNotice.none => '',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return EnsureAppTokens(
      child: BlocConsumer<CaseDetailBloc, CaseDetailState>(
        listenWhen: (p, c) =>
            p.noticeId != c.noticeId && c.notice != CaseDetailNotice.none,
        listener: (context, state) {
          showFeedbackSnackBar(
            ScaffoldMessenger.of(context),
            _noticeText(l10n, state.notice),
          );
        },
        builder: (context, state) {
          switch (state.status) {
            case CaseDetailStatus.loading:
              return const Padding(
                padding: AppTokens.padding16,
                child: AppSkeletonList(),
              );
            case CaseDetailStatus.notAvailable:
              return _NotAvailable(onBack: widget.onBackToList);
            case CaseDetailStatus.failure:
              return ErrorStateView(
                message: state.failure?.message ?? l10n.commonError,
                onRetry: () {
                  final bloc = context.read<CaseDetailBloc>();
                  bloc.add(CaseDetailOpened(bloc.caseId));
                },
              );
            case CaseDetailStatus.loaded:
              return _loaded(context, l10n, state);
          }
        },
      ),
    );
  }

  Widget _statusWidget(AppLocalizations l10n, String status) {
    final parsed = CaseStatus.tryParse(status);
    if (parsed == null) {
      return Text(caseStatusLabel(l10n, status), key: const Key('case-status'));
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: StatusBadge(key: const Key('case-status'), status: parsed),
    );
  }

  Widget _loaded(
    BuildContext context,
    AppLocalizations l10n,
    CaseDetailState state,
  ) {
    final r = state.record!;
    final caps = state.capabilities!;
    final d = r.data;
    String opt(String? v) => (v == null || v.isEmpty) ? l10n.casesNoValue : v;
    String list(List<String> v) => v.isEmpty ? l10n.casesNoValue : v.join(', ');

    final sections = <Widget>[
      _Section(l10n.casesSectionIdentification, [
        _Row(l10n.casesFieldFullName, Text(d.fullName)),
        _Row(l10n.casesFieldNicknames, Text(list(d.nicknames))),
        _Row(l10n.casesFieldAge, Text('${d.age}')),
        _Row(l10n.casesFieldBirthDate, Text(opt(d.birthDate))),
        _Row(l10n.casesFieldGender, Text(d.gender)),
        _Row(l10n.casesFieldNationality, Text(opt(d.nationality))),
        _Row(l10n.casesFieldLanguages, Text(list(d.languages))),
      ]),
      _Section(l10n.casesSectionPhysical, [
        _Row(
          l10n.casesFieldHeight,
          Text(d.heightCm?.toString() ?? l10n.casesNoValue),
        ),
        _Row(l10n.casesFieldBuild, Text(opt(d.build))),
        _Row(l10n.casesFieldHair, Text(opt(d.hair))),
        _Row(l10n.casesFieldFacialFeatures, Text(opt(d.facialFeatures))),
        _Row(l10n.casesFieldSkinTone, Text(opt(d.skinTone))),
        _Row(
          l10n.casesFieldDistinguishingMarks,
          Text(list(d.distinguishingMarks)),
        ),
      ]),
      _Section(l10n.casesSectionDisappearance, [
        _Row(l10n.casesFieldLastSeenAt, LocalTimeText(d.lastSeenAt)),
        _Row(l10n.casesFieldAddress, Text(d.address)),
        _Row(
          '${l10n.casesFieldLatitude} / ${l10n.casesFieldLongitude}',
          Text('${d.lat}, ${d.lon}'),
        ),
        _Row(l10n.casesFieldClothing, Text(d.clothing)),
        _Row(l10n.casesFieldCircumstances, Text(opt(d.circumstances))),
      ]),
      _Section(l10n.casesSectionMedical, [
        _Row(
          l10n.casesFieldUrgentMedication,
          Text(d.needsUrgentMedication ? l10n.casesYes : l10n.casesNo),
        ),
        _Row(l10n.casesFieldMedicationDetails, Text(opt(d.medicationDetails))),
        _Row(
          l10n.casesFieldPhysicalDisabilities,
          Text(opt(d.physicalDisabilities)),
        ),
        _Row(
          l10n.casesFieldCognitiveConditions,
          Text(opt(d.cognitiveConditions)),
        ),
        _Row(l10n.casesFieldNotes, Text(opt(d.notes))),
      ]),
      _Section(l10n.casesSectionLegal, [
        _Row(
          l10n.casesFieldPoliceReportStatus,
          Text(policeStatusLabel(l10n, d.policeReportStatus)),
        ),
        _Row(
          l10n.casesFieldOfficialCaseNumber,
          Text(opt(d.officialCaseNumber)),
        ),
      ]),
      _Section(l10n.casesSectionContact, [
        _Row(l10n.casesFieldContactName, Text(opt(d.contact.fullName))),
        _Row(l10n.casesFieldContactPhone, Text(opt(d.contact.phone))),
        _Row(l10n.casesFieldContactEmail, Text(opt(d.contact.email))),
      ]),
      _Section(l10n.casesSectionMedia, [
        _MediaBlock(media: r.media),
        if (caps.canUpload && widget.onOpenMedia != null) ...[
          const SizedBox(height: AppTokens.space12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              key: const Key('open-media'),
              onPressed: () => widget.onOpenMedia!(r.caseId),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(l10n.mediaScreenTitle),
            ),
          ),
        ],
      ]),
      _Section(l10n.casesSectionStatus, [
        _Row(l10n.casesSectionStatus, _statusWidget(l10n, r.status)),
        _Row(l10n.casesFieldCreatedAt, LocalTimeText(r.createdAt)),
        _Row(l10n.casesFieldUpdatedAt, LocalTimeText(r.updatedAt)),
      ]),
      if ((caps.canPosterReport || caps.canPublish) &&
          widget.publishSlotBuilder != null)
        _Section(l10n.casesSectionPublish, [
          widget.publishSlotBuilder!(context, r, caps),
        ]),
      if (caps.showPublishResults)
        _Section(l10n.casesSectionPublishResults, [
          _PublishBlock(results: r.publishResults),
        ]),
    ];

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: ListView(
          padding: AppTokens.padding16,
          children: [
            Text(
              d.fullName,
              style: Theme.of(context).extension<AppTokens>()!.title,
            ),
            const SizedBox(height: AppTokens.space12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('action-history'),
                  onPressed: () => _toggleHistory(context),
                  child: Text(l10n.casesActionHistory),
                ),
                if (state.canEdit)
                  FilledButton(
                    key: const Key('action-edit'),
                    onPressed: state.busy ? null : () => _edit(context, r),
                    child: Text(l10n.casesActionEdit),
                  ),
                if (caps.canChangeStatus)
                  FilledButton.tonal(
                    key: const Key('action-status'),
                    onPressed: state.busy
                        ? null
                        : () => _changeStatus(context, r),
                    child: Text(l10n.casesActionChangeStatus),
                  ),
                if (caps.showMap && widget.onOpenFollowUp != null)
                  FilledButton.icon(
                    key: const Key('open-follow-up'),
                    onPressed: () => widget.onOpenFollowUp!(r.caseId),
                    icon: const Icon(Icons.map_outlined),
                    label: Text(l10n.mapFollowUpTitle),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (state.busy) const LinearProgressIndicator(),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 1000
                    ? 3
                    : (c.maxWidth >= 600 ? 2 : 1);
                const gap = AppTokens.space12;
                final w = (c.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < sections.length; i++)
                      SizedBox(
                        width: w,
                        child: StaggeredItem(index: i, child: sections[i]),
                      ),
                  ],
                );
              },
            ),
            if (caps.showMap && widget.mapSlotBuilder != null) ...[
              const SizedBox(height: kSectionSpacing),
              SectionHeader(title: l10n.casesSectionFollowUp),
              const SizedBox(height: AppTokens.space8),
              widget.mapSlotBuilder!(context, r, caps),
            ],
            if (_historyVisible) ...[
              const SizedBox(height: kSectionSpacing),
              SectionHeader(title: l10n.casesSectionHistory),
              const SizedBox(height: AppTokens.space8),
              state.historyLoading
                  ? const AppSkeletonList(count: 2, itemHeight: 72)
                  : CaseHistoryList(entries: state.history),
            ],
          ],
        ),
      ),
    );
  }
}

class _NotAvailable extends StatelessWidget {
  const _NotAvailable({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return EmptyStateView(
      key: const Key('case-not-available'),
      icon: Icons.lock_outline,
      title: l10n.casesNotAvailable,
      action: TextButton(
        key: const Key('case-back-to-list'),
        onPressed: onBack,
        child: Text(l10n.casesBackToList),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => BorderedCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title),
        const SizedBox(height: AppTokens.space8),
        ...children,
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).extension<AppTokens>()!.caption),
        value,
      ],
    ),
  );
}

/// Media shown with the presigned URLs returned by the API, verbatim (Req 9.9).
class _MediaBlock extends StatelessWidget {
  const _MediaBlock({required this.media});

  final MediaInfo media;

  Widget _img(String url) =>
      SizedBox(width: 120, child: PhotoFrame(photoUrl: url, aspectRatio: 1));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final main = media.mainPhotoUrl;
    if ((main == null || main.isEmpty) && media.secondaryUrls.isEmpty) {
      return Text(l10n.casesMediaNone);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (main != null && main.isNotEmpty) ...[
          Text(
            l10n.casesMediaMain,
            style: Theme.of(context).extension<AppTokens>()!.caption,
          ),
          const SizedBox(height: 4),
          _img(main),
        ],
        if (media.secondaryUrls.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            l10n.casesMediaSecondary,
            style: Theme.of(context).extension<AppTokens>()!.caption,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final u in media.secondaryUrls) _img(u)],
          ),
        ],
      ],
    );
  }
}

class _PublishBlock extends StatelessWidget {
  const _PublishBlock({required this.results});

  final Map<Channel, PublishResult>? results;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (results == null || results!.isEmpty) {
      return Text(l10n.casesPublishNone, key: const Key('publish-none'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in results!.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(e.key.name, style: Theme.of(context).textTheme.labelLarge),
                Text(publishStatusLabel(l10n, e.value.status)),
                if (e.value.timestamp != null)
                  LocalTimeText(e.value.timestamp!),
                if (e.value.reason != null || e.value.message != null)
                  Text(e.value.message ?? e.value.reason ?? ''),
              ],
            ),
          ),
      ],
    );
  }
}

/// History entries in the given order (the bloc keeps ascending order,
/// Req 9.5), with local time and UTC on hover (Req 9.8).
class CaseHistoryList extends StatelessWidget {
  const CaseHistoryList({super.key, required this.entries});

  final List<HistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (entries.isEmpty) return Text(l10n.casesHistoryEmpty);
    return Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          StaggeredItem(
            index: i,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                bottom: AppTokens.space8,
              ),
              child: BorderedCard(
                key: Key('history-$i'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entries[i].eventType,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        LocalTimeText(entries[i].timestamp),
                      ],
                    ),
                    if (entries[i].previousStatus != null ||
                        entries[i].newStatus != null)
                      Text(
                        '${l10n.casesHistoryPreviousStatus}: ${_s(l10n, entries[i].previousStatus)}  →  '
                        '${l10n.casesHistoryNewStatus}: ${_s(l10n, entries[i].newStatus)}',
                      ),
                    if (entries[i].note != null && entries[i].note!.isNotEmpty)
                      Text('${l10n.casesHistoryNote}: ${entries[i].note}'),
                    if (entries[i].author != null)
                      Text('${l10n.casesHistoryAuthor}: ${entries[i].author}'),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _s(AppLocalizations l10n, String? s) =>
      s == null ? l10n.casesNoValue : caseStatusLabel(l10n, s);
}

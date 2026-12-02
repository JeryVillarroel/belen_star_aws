import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/features/case_map/presentation/case_map_section.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Follow-up screen `/cases/:id/follow-up`: the Case_Map and the
/// Sighting_List of a case (Req 9.10, 9.27). Needs a [CasesRepository] and a
/// `CaseMapRepository` above it. The map shows only for staff and the owner.
class CaseFollowUpScreen extends StatelessWidget {
  const CaseFollowUpScreen({
    super.key,
    required this.caseId,
    required this.viewer,
    required this.onBackToCase,
  });

  final String caseId;
  final Viewer viewer;
  final VoidCallback onBackToCase;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (c) =>
        CaseDetailBloc(c.read<CasesRepository>(), viewer)
          ..add(CaseDetailOpened(caseId)),
    child: _FollowUpView(onBackToCase: onBackToCase),
  );
}

class _FollowUpView extends StatelessWidget {
  const _FollowUpView({required this.onBackToCase});

  final VoidCallback onBackToCase;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<CaseDetailBloc, CaseDetailState>(
      builder: (context, state) {
        switch (state.status) {
          case CaseDetailStatus.loading:
            return const Padding(
              padding: EdgeInsets.all(16),
              child: LoadingSkeleton(),
            );
          case CaseDetailStatus.notAvailable:
            return _Message(text: l10n.casesNotAvailable, onBack: onBackToCase);
          case CaseDetailStatus.failure:
            return ErrorRetry(
              message: state.failure?.message ?? l10n.commonError,
              onRetry: () {
                final bloc = context.read<CaseDetailBloc>();
                bloc.add(CaseDetailOpened(bloc.caseId));
              },
            );
          case CaseDetailStatus.loaded:
            final record = state.record!;
            final caps = state.capabilities!;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: Breakpoint.maxContentWidth,
                ),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      l10n.mapFollowUpTitle,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      record.data.fullName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('follow-up-back'),
                        onPressed: onBackToCase,
                        icon: const Icon(Icons.arrow_back),
                        label: Text(l10n.mapFollowUpBack),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (caps.showMap)
                      buildCaseMapSlot(context, record, caps)
                    else
                      Text(
                        l10n.casesNotAvailable,
                        key: const Key('follow-up-no-map'),
                      ),
                  ],
                ),
              ),
            );
        }
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.onBack});

  final String text;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.lock_outline, size: 40),
        const SizedBox(height: 8),
        Text(text, key: const Key('follow-up-not-available')),
        const SizedBox(height: 12),
        TextButton(
          onPressed: onBack,
          child: Text(AppLocalizations.of(context)!.casesBackToList),
        ),
      ],
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/models/case_models.dart' show CaseStatus;
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/features/admin/bloc/admin_users_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Localized message of an admin failure (Req 15.5, 15.6). For HTTP 502 the
/// failing step is shown when present.
String adminFailureMessage(AppLocalizations l10n, Failure f) => switch (f) {
  CannotDisableSelfFailure() => l10n.adminErrCannotDisableSelf,
  LastAdminFailure() => l10n.adminErrLastAdmin,
  ServerFailure(:final step) when step != null && step.isNotEmpty =>
    l10n.adminErrStep(step),
  _ => f.message,
};

String adminStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      userEnabled => l10n.adminStatusEnabled,
      userDisabled => l10n.adminStatusDisabled,
      _ => status,
    };

/// Admin user list. Creates its own [AdminUsersBloc] from the
/// [AdminRepository] in context.
class AdminUsersScreen extends StatelessWidget {
  const AdminUsersScreen({super.key, required this.onOpenUserStats});

  /// Called with the user sub to open the statistics of one user.
  final void Function(String userSub) onOpenUserStats;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (c) =>
        AdminUsersBloc(c.read<AdminRepository>())
          ..add(const AdminUsersLoaded()),
    child: AdminUsersView(onOpenUserStats: onOpenUserStats),
  );
}

/// View over an ambient [AdminUsersBloc].
class AdminUsersView extends StatelessWidget {
  const AdminUsersView({super.key, required this.onOpenUserStats});

  final void Function(String userSub) onOpenUserStats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocConsumer<AdminUsersBloc, AdminUsersState>(
      listenWhen: (p, c) =>
          c.actionSeq != p.actionSeq && c.actionFailure != null,
      listener: (context, state) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(adminFailureMessage(l10n, state.actionFailure!)),
          ),
        );
      },
      builder: (context, state) {
        final bloc = context.read<AdminUsersBloc>();
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The header scrolls when it would not fit (large text on
                // small screens) so it never overflows into the list below.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height / 3,
                  ),
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: AppTokens.padding16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PageHeader(
                            title: l10n.adminUsersTitle,
                            maxWidth: double.infinity,
                            action: IconButton(
                              tooltip: l10n.actionRefresh,
                              onPressed: () =>
                                  bloc.add(const AdminUsersLoaded()),
                              icon: const Icon(Icons.refresh),
                            ),
                          ),
                          Wrap(
                            spacing: AppTokens.space12,
                            runSpacing: AppTokens.space12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 220,
                                child: DropdownButtonFormField<String?>(
                                  key: const Key('admin-status-filter'),
                                  iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
                                  initialValue: state.statusFilter,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: l10n.adminStatusFilter,
                                  ),
                                  items: [
                                    DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text(l10n.adminStatusAll),
                                    ),
                                    for (final s in adminUserStatusValues)
                                      DropdownMenuItem<String?>(
                                        value: s,
                                        child: Text(adminStatusLabel(l10n, s)),
                                      ),
                                  ],
                                  onChanged: (v) => bloc.add(
                                    AdminUsersStatusFilterChanged(v),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 160,
                                child: DropdownButtonFormField<int>(
                                  key: const Key('admin-page-size'),
                                  iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
                                  initialValue: state.limit,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: l10n.adminPageSize,
                                  ),
                                  items: [
                                    for (final n in _limitOptions(state.limit))
                                      DropdownMenuItem(
                                        value: n,
                                        child: Text('$n'),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      bloc.add(AdminUsersLimitChanged(v));
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(child: _body(context, l10n, state, bloc)),
              ],
            ),
          ),
        );
      },
    );
  }

  static List<int> _limitOptions(int current) {
    final s = <int>{1, 10, 20, 50, 100, current}.toList()..sort();
    return s;
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    AdminUsersState state,
    AdminUsersBloc bloc,
  ) {
    switch (state.status) {
      case AdminUsersStatus.loading:
        return const Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: AppTokens.space16,
          ),
          child: SingleChildScrollView(
            physics: NeverScrollableScrollPhysics(),
            child: AppSkeletonList(),
          ),
        );
      case AdminUsersStatus.failure:
        return ErrorStateView(
          message: state.failure == null
              ? l10n.adminLoadError
              : adminFailureMessage(l10n, state.failure!),
          onRetry: () => bloc.add(const AdminUsersLoaded()),
        );
      case AdminUsersStatus.loaded:
        final users = state.users.items;
        if (users.isEmpty) return EmptyStateView(title: l10n.adminEmpty);
        final token = state.users.nextToken;
        final expanded =
            Breakpoint.of(MediaQuery.sizeOf(context).width) ==
            Breakpoint.expanded;
        return ListView.builder(
          padding: AppTokens.padding16,
          itemCount: users.length + (token != null ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == users.length) {
              return Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  vertical: AppTokens.space8,
                ),
                child: Center(
                  child: state.loadingMore
                      ? const CircularProgressIndicator()
                      : OutlinedButton(
                          key: const Key('admin-load-more'),
                          onPressed: () => bloc.add(AdminUsersLoadMore(token!)),
                          child: Text(l10n.adminLoadMore),
                        ),
                ),
              );
            }
            return StaggeredItem(
              index: i,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  bottom: AppTokens.space12,
                ),
                child: _UserRow(
                  user: users[i],
                  busy: state.busySub == users[i].userSub,
                  l10n: l10n,
                  onOpenStats: onOpenUserStats,
                  tabular: expanded,
                ),
              ),
            );
          },
        );
    }
  }
}

/// Status pill: icon plus text, so state is never conveyed by color alone.
class _UserStatusBadge extends StatelessWidget {
  const _UserStatusBadge({required this.user, required this.l10n});

  final AdminUser user;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final enabled = user.status == userEnabled;
    final style = tokens.status.of(
      enabled ? CaseStatus.activo : CaseStatus.cerrado,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: AppTokens.radius8,
        border: Border.all(color: style.border),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppTokens.space8,
          vertical: AppTokens.space4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              enabled ? Icons.check_circle_outline : Icons.block,
              size: 16,
              color: style.foreground,
            ),
            const SizedBox(width: AppTokens.space4),
            Flexible(
              child: Text(
                adminStatusLabel(l10n, user.status),
                key: Key('admin-status-${user.userSub}'),
                style: tokens.label.copyWith(color: style.foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One user: a table row at expanded width, a card otherwise.
class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.busy,
    required this.l10n,
    required this.onOpenStats,
    required this.tabular,
  });

  final AdminUser user;
  final bool busy;
  final AppLocalizations l10n;
  final void Function(String userSub) onOpenStats;
  final bool tabular;

  Widget _actions(BuildContext context, bool enabled) => Wrap(
    spacing: AppTokens.space8,
    runSpacing: AppTokens.space8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      TextButton(
        key: Key('admin-stats-${user.userSub}'),
        onPressed: () => onOpenStats(user.userSub),
        child: Text(l10n.adminViewStats),
      ),
      if (busy)
        const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      else
        OutlinedButton(
          key: Key('admin-toggle-${user.userSub}'),
          onPressed: () => _toggle(context, enabled),
          child: Text(enabled ? l10n.adminDisable : l10n.adminEnable),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final enabled = user.status == userEnabled;
    final whatsapp = user.whatsappVerified
        ? l10n.adminWhatsappVerified
        : l10n.adminWhatsappNotVerified;
    final badge = _UserStatusBadge(user: user, l10n: l10n);

    if (tabular) {
      final muted = tokens.body.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      return BorderedCard(
        key: Key('admin-user-${user.userSub}'),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.fullName, style: tokens.subtitle),
                  Text(user.email, style: muted),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${l10n.adminPhone}: ${user.phone}',
                style: tokens.body,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${l10n.adminCountry}: ${user.country}',
                style: tokens.body,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${l10n.adminProfile}: ${user.profile}',
                style: tokens.body,
              ),
            ),
            Expanded(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: badge,
              ),
            ),
            Expanded(flex: 2, child: Text(whatsapp, style: tokens.body)),
            Expanded(flex: 4, child: _actions(context, enabled)),
          ],
        ),
      );
    }

    return BorderedCard(
      key: Key('admin-user-${user.userSub}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(user.fullName, style: tokens.subtitle),
          const SizedBox(height: AppTokens.space8),
          Wrap(
            spacing: AppTokens.space12,
            runSpacing: AppTokens.space4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(user.email, style: tokens.body),
              Text('${l10n.adminPhone}: ${user.phone}', style: tokens.body),
              Text('${l10n.adminCountry}: ${user.country}', style: tokens.body),
              Text('${l10n.adminProfile}: ${user.profile}', style: tokens.body),
              badge,
              Text(whatsapp, style: tokens.body),
            ],
          ),
          const SizedBox(height: AppTokens.space12),
          _actions(context, enabled),
        ],
      ),
    );
  }

  Future<void> _toggle(BuildContext context, bool enabled) async {
    final bloc = context.read<AdminUsersBloc>();
    final reason = await showAdminStatusDialog(
      context,
      name: user.fullName,
      disabling: enabled,
    );
    if (reason == null) return;
    bloc.add(
      AdminUsersStatusToggled(
        user.userSub,
        enabled ? userDisabled : userEnabled,
        reason: reason,
      ),
    );
  }
}

/// Asks for confirmation and an optional reason of at most 500 characters
/// (Req 15.4). Returns the reason, or null when cancelled.
Future<String?> showAdminStatusDialog(
  BuildContext context, {
  required String name,
  required bool disabling,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _StatusDialog(name: name, disabling: disabling),
  );
}

class _StatusDialog extends StatefulWidget {
  const _StatusDialog({required this.name, required this.disabling});

  final String name;
  final bool disabling;

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(
        widget.disabling ? l10n.adminDisableTitle : l10n.adminEnableTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.name),
          const SizedBox(height: AppTokens.space12),
          TextField(
            key: const Key('admin-reason'),
            controller: _reason,
            maxLength: adminReasonMax,
            maxLines: 3,
            decoration: InputDecoration(labelText: l10n.adminReasonLabel),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('admin-dialog-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          key: const Key('admin-dialog-confirm'),
          onPressed: () => Navigator.of(context).pop(_reason.text),
          child: Text(l10n.actionConfirm),
        ),
      ],
    );
  }
}

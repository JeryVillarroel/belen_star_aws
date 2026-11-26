import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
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
        create: (c) => AdminUsersBloc(c.read<AdminRepository>())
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(adminFailureMessage(l10n, state.actionFailure!))));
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
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l10n.adminUsersTitle,
                          style: Theme.of(context).textTheme.headlineSmall),
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String?>(
                          key: const Key('admin-status-filter'),
                          initialValue: state.statusFilter,
                          isExpanded: true,
                          decoration:
                              InputDecoration(labelText: l10n.adminStatusFilter),
                          items: [
                            DropdownMenuItem<String?>(
                                value: null, child: Text(l10n.adminStatusAll)),
                            for (final s in adminUserStatusValues)
                              DropdownMenuItem<String?>(
                                  value: s,
                                  child: Text(adminStatusLabel(l10n, s))),
                          ],
                          onChanged: (v) =>
                              bloc.add(AdminUsersStatusFilterChanged(v)),
                        ),
                      ),
                      SizedBox(
                        width: 160,
                        child: DropdownButtonFormField<int>(
                          key: const Key('admin-page-size'),
                          initialValue: state.limit,
                          isExpanded: true,
                          decoration:
                              InputDecoration(labelText: l10n.adminPageSize),
                          items: [
                            for (final n in _limitOptions(state.limit))
                              DropdownMenuItem(value: n, child: Text('$n')),
                          ],
                          onChanged: (v) {
                            if (v != null) bloc.add(AdminUsersLimitChanged(v));
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.actionRefresh,
                        onPressed: () => bloc.add(const AdminUsersLoaded()),
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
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

  Widget _body(BuildContext context, AppLocalizations l10n,
      AdminUsersState state, AdminUsersBloc bloc) {
    switch (state.status) {
      case AdminUsersStatus.loading:
        return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: LoadingSkeleton());
      case AdminUsersStatus.failure:
        return ErrorRetry(
          message: state.failure == null
              ? l10n.adminLoadError
              : adminFailureMessage(l10n, state.failure!),
          onRetry: () => bloc.add(const AdminUsersLoaded()),
        );
      case AdminUsersStatus.loaded:
        final users = state.users.items;
        if (users.isEmpty) return Center(child: Text(l10n.adminEmpty));
        final token = state.users.nextToken;
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: users.length + (token != null ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == users.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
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
              child: _UserTile(
                user: users[i],
                busy: state.busySub == users[i].userSub,
                l10n: l10n,
                onOpenStats: onOpenUserStats,
              ),
            );
          },
        );
    }
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({
    required this.user,
    required this.busy,
    required this.l10n,
    required this.onOpenStats,
  });

  final AdminUser user;
  final bool busy;
  final AppLocalizations l10n;
  final void Function(String userSub) onOpenStats;

  @override
  Widget build(BuildContext context) {
    final enabled = user.status == userEnabled;
    return Card(
      child: ListTile(
        key: Key('admin-user-${user.userSub}'),
        title: Text(user.fullName),
        subtitle: Wrap(
          spacing: 12,
          children: [
            Text(user.email),
            Text('${l10n.adminPhone}: ${user.phone}'),
            Text('${l10n.adminCountry}: ${user.country}'),
            Text('${l10n.adminProfile}: ${user.profile}'),
            Text(adminStatusLabel(l10n, user.status),
                key: Key('admin-status-${user.userSub}')),
            Text(user.whatsappVerified
                ? l10n.adminWhatsappVerified
                : l10n.adminWhatsappNotVerified),
          ],
        ),
        trailing: Wrap(
          spacing: 8,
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
                  child: CircularProgressIndicator(strokeWidth: 2))
            else
              OutlinedButton(
                key: Key('admin-toggle-${user.userSub}'),
                onPressed: () => _toggle(context, enabled),
                child: Text(enabled ? l10n.adminDisable : l10n.adminEnable),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggle(BuildContext context, bool enabled) async {
    final bloc = context.read<AdminUsersBloc>();
    final reason = await showAdminStatusDialog(context,
        name: user.fullName, disabling: enabled);
    if (reason == null) return;
    bloc.add(AdminUsersStatusToggled(
        user.userSub, enabled ? userDisabled : userEnabled,
        reason: reason));
  }
}

/// Asks for confirmation and an optional reason of at most 500 characters
/// (Req 15.4). Returns the reason, or null when cancelled.
Future<String?> showAdminStatusDialog(BuildContext context,
    {required String name, required bool disabling}) {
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
          widget.disabling ? l10n.adminDisableTitle : l10n.adminEnableTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.name),
          const SizedBox(height: 12),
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

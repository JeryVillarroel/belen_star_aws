import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/core/validation/date_range.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/admin/bloc/admin_stats_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/admin/presentation/admin_users_screen.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Global statistics, or the statistics of one user when [userSub] is set
/// (Req 15.7, 15.8). Creates its own [AdminStatsBloc].
class AdminStatsScreen extends StatelessWidget {
  const AdminStatsScreen({super.key, this.userSub});

  final String? userSub;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (c) =>
        AdminStatsBloc(c.read<AdminRepository>(), userSub: userSub)
          ..add(const AdminStatsLoaded()),
    child: AdminStatsView(perUser: userSub != null),
  );
}

/// View over an ambient [AdminStatsBloc].
class AdminStatsView extends StatefulWidget {
  const AdminStatsView({super.key, this.perUser = false});

  final bool perUser;

  @override
  State<AdminStatsView> createState() => _AdminStatsViewState();
}

class _AdminStatsViewState extends State<AdminStatsView> {
  late final TextEditingController _from;
  late final TextEditingController _to;
  String? _formatError;

  @override
  void initState() {
    super.initState();
    final r = context.read<AdminStatsBloc>().state.range;
    _from = TextEditingController(text: r.fromParam);
    _to = TextEditingController(text: r.toParam);
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _apply() {
    final f = parseDate(_from.text.trim());
    final t = parseDate(_to.text.trim());
    if (f == null || t == null) {
      setState(() => _formatError = ValidationCode.invalidFormat);
      return;
    }
    setState(() => _formatError = null);
    context.read<AdminStatsBloc>().add(AdminStatsRangeChanged(DateRange(f, t)));
  }

  String? _rangeMessage(AppLocalizations l10n, AdminStatsState s) {
    if (_formatError != null) return l10n.adminRangeInvalid;
    return switch (s.rangeError) {
      ValidationCode.rangeOrder => l10n.adminRangeOrder,
      ValidationCode.rangeTooLong => l10n.adminRangeTooLong,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<AdminStatsBloc, AdminStatsState>(
      builder: (context, state) {
        final error = _rangeMessage(l10n, state);
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: ListView(
              padding: AppTokens.padding16,
              children: [
                PageHeader(
                  title: widget.perUser
                      ? l10n.adminUserStatsTitle
                      : l10n.adminStatsTitle,
                  maxWidth: double.infinity,
                ),
                Wrap(
                  spacing: AppTokens.space12,
                  runSpacing: AppTokens.space12,
                  crossAxisAlignment: WrapCrossAlignment.start,
                  children: [
                    SizedBox(
                      width: 200,
                      child: TextField(
                        key: const Key('admin-range-from'),
                        controller: _from,
                        decoration: InputDecoration(
                          labelText: l10n.adminFrom,
                          errorText: error,
                          errorMaxLines: 2,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: TextField(
                        key: const Key('admin-range-to'),
                        controller: _to,
                        decoration: InputDecoration(labelText: l10n.adminTo),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: AppTokens.space8,
                      ),
                      child: FilledButton(
                        key: const Key('admin-range-apply'),
                        onPressed: _apply,
                        child: Text(l10n.adminApply),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space16),
                _content(context, l10n, state),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _content(
    BuildContext context,
    AppLocalizations l10n,
    AdminStatsState state,
  ) {
    final bloc = context.read<AdminStatsBloc>();
    if (state.status == AdminStatsStatus.failure) {
      return SizedBox(
        height: 160,
        child: ErrorStateView(
          message: state.failure == null
              ? l10n.adminStatsLoadError
              : adminFailureMessage(l10n, state.failure!),
          onRetry: () => bloc.add(const AdminStatsLoaded()),
        ),
      );
    }
    final stats = state.stats;
    if (stats == null) {
      return state.status == AdminStatsStatus.loading
          ? const AppSkeletonList(count: 3, itemHeight: 72)
          : const SizedBox.shrink();
    }
    return Opacity(
      opacity: state.status == AdminStatsStatus.loading ? 0.5 : 1,
      child: _StatsBody(stats: stats, l10n: l10n),
    );
  }
}

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.stats, required this.l10n});

  final AdminStats stats;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final notif = stats.notifications;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppTokens.space12,
          runSpacing: AppTokens.space12,
          children: [
            _Counter(
              id: 'casesCreated',
              label: l10n.adminCasesCreated,
              value: stats.casesCreated,
            ),
            _Counter(
              id: 'statusChanges',
              label: l10n.adminStatusChanges,
              value: stats.statusChanges,
            ),
            _Counter(
              id: 'publishAttempts',
              label: l10n.adminPublishAttempts,
              value: stats.publishAttempts.total,
            ),
            _Counter(
              id: 'sightingsReported',
              label: l10n.adminSightingsReported,
              value: stats.sightingsReported,
            ),
            _Counter(
              id: 'posterGenerations',
              label: l10n.adminPosterGenerations,
              value: stats.posterGenerations,
            ),
            _Counter(
              id: 'reportGenerations',
              label: l10n.adminReportGenerations,
              value: stats.reportGenerations,
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space16),
        Wrap(
          spacing: AppTokens.space16,
          runSpacing: AppTokens.space16,
          children: [
            _ChartCard(
              title: '${l10n.adminPublishAttempts}: ${l10n.adminByChannel}',
              data: stats.publishAttempts.byChannel,
              emptyText: l10n.adminNoData,
            ),
            _ChartCard(
              title: '${l10n.adminPublishAttempts}: ${l10n.adminByResult}',
              data: stats.publishAttempts.byResult,
              emptyText: l10n.adminNoData,
            ),
            _ChartCard(
              title: '${l10n.adminNotifications}: ${l10n.adminByChannel}',
              data: notif['byChannel'] ?? const {},
              emptyText: l10n.adminNoData,
            ),
            _ChartCard(
              title: '${l10n.adminNotifications}: ${l10n.adminByResult}',
              data: notif['byResult'] ?? const {},
              emptyText: l10n.adminNoData,
            ),
            _ChartCard(
              title: l10n.adminPosterGenerations,
              data: stats.posterByResult,
              emptyText: l10n.adminNoData,
            ),
            _ChartCard(
              title: l10n.adminReportGenerations,
              data: stats.reportByResult,
              emptyText: l10n.adminNoData,
            ),
          ],
        ),
      ],
    );
  }
}

/// Counter that animates from 0 to [value] (skipped with reduced motion).
class _Counter extends StatelessWidget {
  const _Counter({required this.id, required this.label, required this.value});

  final String id;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final style = tokens.title;
    return SizedBox(
      width: 200,
      child: BorderedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: tokens.label),
            const SizedBox(height: AppTokens.space8),
            reduceMotion(context)
                ? Text('$value', key: Key('stat-$id'), style: style)
                : TweenAnimationBuilder<int>(
                    tween: IntTween(begin: 0, end: value),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) =>
                        Text('$v', key: Key('stat-$id'), style: style),
                  ),
          ],
        ),
      ),
    );
  }
}

/// Bar chart of a `key -> count` map with a text legend below it.
class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.data,
    required this.emptyText,
  });

  final String title;
  final Map<String, int> data;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final keys = data.keys.toList()..sort();
    final scheme = Theme.of(context).colorScheme;
    final maxY = data.values.fold<int>(0, (a, b) => a > b ? a : b);
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final summary = [for (final k in keys) '$k: ${data[k]}'].join(', ');
    return SizedBox(
      width: 360,
      child: BorderedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: title),
            const SizedBox(height: AppTokens.space12),
            if (keys.isEmpty)
              Text(emptyText, style: tokens.body)
            else ...[
              SizedBox(
                height: 160,
                child: Semantics(
                  label: '$title. $summary',
                  excludeSemantics: true,
                  child: BarChart(
                    BarChartData(
                      maxY: (maxY == 0 ? 1 : maxY * 1.2).toDouble(),
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: const AxisTitles(),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            getTitlesWidget: (v, meta) {
                              final i = v.toInt();
                              if (i < 0 || i >= keys.length) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                child: Text(
                                  keys[i],
                                  style: tokens.caption,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < keys.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: data[keys[i]]!.toDouble(),
                                color: scheme.primary,
                                width: 18,
                                borderRadius: AppTokens.radius6,
                              ),
                            ],
                          ),
                      ],
                    ),
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 600),
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.space8),
              Wrap(
                spacing: AppTokens.space12,
                children: [
                  for (final k in keys)
                    Text('$k: ${data[k]}', style: tokens.body),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

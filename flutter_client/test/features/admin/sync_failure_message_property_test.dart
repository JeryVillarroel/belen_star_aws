import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/features/admin/bloc/sync_monitor_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/admin/presentation/sync_monitor_screen.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:belen_star/l10n/app_localizations_en.dart';
import 'package:belen_star/l10n/app_localizations_es.dart';

// Feature: admin-oracle-sync-monitor, Property 9: each Oracle failure has its
// own localized message and the screen offers a retry.
// **Validates: Requirements 7.5**

/// Repository whose three sync reads always throw [failure].
class _FailingRepo implements AdminRepository {
  _FailingRepo(this.failure);
  final Failure failure;

  @override
  Future<SyncPage<SyncStatusRow>> syncStatus() async => throw failure;

  @override
  Future<SyncPage<SyncedCaseRow>> syncCases(
          {String? status, int limit = 25, String? nextToken}) async =>
      throw failure;

  @override
  Future<SyncPage<SyncErrorRow>> syncErrors(
          {String? state, int limit = 25, String? nextToken}) async =>
      throw failure;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final List<Failure> _oracleFailures = <Failure>[
  const SyncDisabledFailure(message: 'x'),
  const OracleUnavailableFailure(message: 'x'),
  const OracleQueryFailedFailure(message: 'x'),
  const OracleTimeoutFailure(message: 'x'),
];

Widget _host(Locale locale, Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  final locales = <(Locale, AppLocalizations)>[
    (const Locale('es'), AppLocalizationsEs()),
    (const Locale('en'), AppLocalizationsEn()),
  ];

  for (final (locale, l10n) in locales) {
    test('${locale.languageCode}: four messages are non-empty and distinct '
        'from each other and from the generic message', () {
      final messages = [
        for (final f in _oracleFailures) syncFailureMessage(l10n, f),
      ];
      final generic = syncFailureMessage(
          l10n, const ServerFailure(status: 500));
      for (final m in messages) {
        expect(m.trim(), isNotEmpty);
        expect(m, isNot(generic));
        expect(m, isNot(kGenericServerMessage));
      }
      expect(messages.toSet().length, messages.length);
    });

    for (final f in _oracleFailures) {
      testWidgets('${locale.languageCode}: ${f.code} shows its message and '
          'a retry control', (tester) async {
        await tester.pumpWidget(_host(
          locale,
          BlocProvider(
            create: (_) => SyncMonitorBloc(_FailingRepo(f))
              ..add(const SyncStatusLoaded())
              ..add(const SyncCasesLoaded())
              ..add(const SyncErrorsLoaded()),
            child: const SyncMonitorView(),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byType(ErrorStateView), findsWidgets);
        expect(find.text(l10n.actionRetry), findsWidgets);
        expect(find.text(syncFailureMessage(l10n, f)), findsWidgets);
      });
    }
  }
}

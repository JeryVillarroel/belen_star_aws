// PublishSection channel switches (Requirement 20.16 to 20.21), in both themes.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/features/publish/bloc/publish_bloc.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';
import 'package:belen_star/features/publish/presentation/publish_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _Repo implements PublishRepository {
  final List<List<Channel>> publishArgs = [];
  @override
  Future<PosterResult> poster(String caseId, {String lang = 'es'}) async =>
      const PosterResult(posterUrl: 'https://x/p.png');
  @override
  Future<ReportResult> report(String caseId, {String lang = 'es'}) =>
      Future.error(StateError('unused'));
  @override
  Future<Map<Channel, PublishResult>> publish(
    String caseId,
    List<Channel> channels, {
    String lang = 'es',
  }) async {
    publishArgs.add(channels);
    return {
      for (final c in channels)
        c: PublishResult(channel: c, status: PublishStatus.success),
    };
  }

  @override
  Future<PublishResult> retry(
    String caseId,
    Channel channel, {
    String lang = 'es',
  }) async => PublishResult(channel: channel, status: PublishStatus.success);
}

const _caps = CaseCapabilities(
  showMap: true,
  showPublishResults: true,
  canEdit: true,
  canChangeStatus: true,
  canPublish: true,
  canPosterReport: true,
  canUpload: true,
  isOwner: true,
);

Future<PublishBloc> _pump(
  WidgetTester tester,
  ThemeData theme,
  _Repo repo, {
  Map<Channel, PublishResult> initial = const {},
}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final bloc = PublishBloc(
    repository: repo,
    caseId: 'c1',
    capabilities: _caps,
    initialResults: initial,
  );
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BlocProvider.value(
            value: bloc,
            child: PublishSection(
              capabilities: _caps,
              onOpenUrl: (_) {},
              onDownloadUrl: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return bloc;
}

bool _submitEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('publish-submit')))
        .onPressed !=
    null;

Future<void> _toggle(WidgetTester tester, String channel) async {
  await tester.tap(find.byKey(Key('channel-$channel')));
  await tester.pump();
}

void main() {
  final themes = {'light': AppTheme.light(), 'dark': AppTheme.dark()};
  for (final e in themes.entries) {
    group('PublishSection (${e.key})', () {
      testWidgets('shows facebook and whatsapp switches, no tiktok', (
        tester,
      ) async {
        await _pump(tester, e.value, _Repo());
        expect(find.byKey(const Key('channel-facebook')), findsOneWidget);
        expect(find.byKey(const Key('channel-whatsapp')), findsOneWidget);
        expect(find.byKey(const Key('channel-tiktok')), findsNothing);
        expect(
          tester.widget(find.byKey(const Key('channel-facebook'))),
          isA<SwitchListTile>(),
        );
        expect(
          tester.widget(find.byKey(const Key('channel-whatsapp'))),
          isA<SwitchListTile>(),
        );
        expect(find.text('Facebook'), findsOneWidget);
        expect(find.text('WhatsApp'), findsOneWidget);
        expect(find.text('Tiktok'), findsNothing);
      });

      testWidgets('submit is enabled only with at least one channel on', (
        tester,
      ) async {
        await _pump(tester, e.value, _Repo());
        expect(_submitEnabled(tester), isFalse);
        await _toggle(tester, 'facebook');
        expect(_submitEnabled(tester), isTrue);
        await _toggle(tester, 'whatsapp');
        expect(_submitEnabled(tester), isTrue);
        await _toggle(tester, 'facebook');
        expect(_submitEnabled(tester), isTrue);
        await _toggle(tester, 'whatsapp');
        expect(_submitEnabled(tester), isFalse);
      });

      testWidgets('PublishSubmitted carries only the enabled channels', (
        tester,
      ) async {
        final repo = _Repo();
        await _pump(tester, e.value, repo);
        await _toggle(tester, 'whatsapp');
        await tester.tap(find.byKey(const Key('publish-submit')));
        await tester.pumpAndSettle();
        expect(repo.publishArgs, [
          [Channel.whatsapp],
        ]);
        expect(find.byKey(const Key('result-whatsapp')), findsOneWidget);
        expect(find.byKey(const Key('result-facebook')), findsNothing);
      });

      testWidgets('both channels on publishes both', (tester) async {
        final repo = _Repo();
        await _pump(tester, e.value, repo);
        await _toggle(tester, 'facebook');
        await _toggle(tester, 'whatsapp');
        await tester.tap(find.byKey(const Key('publish-submit')));
        await tester.pumpAndSettle();
        expect(repo.publishArgs.single.toSet(), {
          Channel.facebook,
          Channel.whatsapp,
        });
      });

      testWidgets('existing tiktok results still render', (tester) async {
        await _pump(
          tester,
          e.value,
          _Repo(),
          initial: const {
            Channel.tiktok: PublishResult(
              channel: Channel.tiktok,
              status: PublishStatus.failed,
            ),
            Channel.facebook: PublishResult(
              channel: Channel.facebook,
              status: PublishStatus.success,
            ),
          },
        );
        expect(find.byKey(const Key('result-tiktok')), findsOneWidget);
        expect(find.byKey(const Key('result-facebook')), findsOneWidget);
        expect(find.byKey(const Key('channel-tiktok')), findsNothing);
      });

      testWidgets('poster and report buttons are secondary FilledButtons', (
        tester,
      ) async {
        await _pump(tester, e.value, _Repo());
        final secondary = e.value.colorScheme.secondary;
        for (final k in ['poster-action', 'report-action', 'publish-submit']) {
          final f = find.byKey(Key(k));
          expect(tester.widget(f), isA<FilledButton>());
          final style = tester.widget<FilledButton>(f).style;
          final bg = (style ?? e.value.filledButtonTheme.style)!
              .backgroundColor!
              .resolve(<WidgetState>{});
          expect(bg, secondary);
        }
      });
    });
  }
}

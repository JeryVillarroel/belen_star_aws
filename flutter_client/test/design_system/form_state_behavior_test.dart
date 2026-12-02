// Widget tests for form and state behavior in light and dark (task 13.3).
//
// Covers AppFormField errors and focus ring, focus on the first invalid field
// (case form, case edit, sighting form), disabled submit with progress,
// ErrorStateView retry, EmptyStateView, skeleton loading and the success
// snackbar.
//
// Validates: Requirements 9.3, 9.4, 11.6, 11.7, 13.3, 1.10, 19.1, 19.5,
// 19.6, 19.11
import 'dart:async';

import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/app_snack_bar.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/case_form/presentation/case_form_screen.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_edit_screen.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';
import 'package:belen_star/features/sightings/bloc/sighting_form_bloc.dart';
import 'package:belen_star/features/sightings/bloc/sighting_list_bloc.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';
import 'package:belen_star/features/sightings/presentation/sighting_form_screen.dart';
import 'package:belen_star/features/sightings/presentation/sighting_list_view.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/pump_in_themes.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

ThemeData _themeOf(WidgetTester tester, Finder f) =>
    Theme.of(tester.element(f.first));

int _rgb(Color c) => c.toARGB32() & 0xFFFFFF;

bool _hasFocus(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    )
    .focusNode
    .hasFocus;

Future<void> _type(WidgetTester tester, Finder field, String text) =>
    tester.enterText(
      find.descendant(of: field, matching: find.byType(EditableText)),
      text,
    );

Finder _keyed(String key) => find.byKey(Key(key));

bool _inLiveRegion(WidgetTester tester, Finder f) {
  SemanticsNode? n = tester.getSemantics(f.first);
  while (n != null) {
    // ignore: deprecated_member_use
    if (n.getSemanticsData().hasFlag(SemanticsFlag.isLiveRegion)) return true;
    n = n.parent;
  }
  return false;
}

/// A disabled Material 3 button paints with the theme's `onSurface`.
void _expectDisabledFromTheme(WidgetTester tester, Finder button) {
  final theme = _themeOf(tester, button);
  final material = tester.widget<Material>(
    find.descendant(of: button, matching: find.byType(Material)).first,
  );
  expect(_rgb(material.color!), _rgb(theme.colorScheme.onSurface));
}

Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
}

Future<void> _pumpFrames(WidgetTester tester, [int n = 3]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump();
  }
}

class _MockUploader extends Mock implements MediaUploader {}

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

class _SightingsRepo implements SightingsRepository {
  _SightingsRepo({this.createGate});
  Completer<String>? createGate;
  final List<Object> listOutcomes = [];
  Completer<List<Sighting>>? listGate;
  int creates = 0;
  int lists = 0;

  @override
  Future<String> create(String caseId, SightingSubmission s) {
    creates++;
    return createGate?.future ?? Future.value('sid-1');
  }

  @override
  Future<List<Sighting>> list(String caseId) async {
    lists++;
    if (listGate != null) return listGate!.future;
    final outcome = listOutcomes.isEmpty
        ? const <Sighting>[]
        : listOutcomes.removeAt(0);
    if (outcome is Failure) throw outcome;
    return outcome as List<Sighting>;
  }
}

class _CaseRegRepo implements CaseRegistrationRepository {
  Completer<String>? createGate;
  int creates = 0;

  @override
  Future<CodeIssue> requestCode() async => CodeIssue(
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    resendAvailableAt: DateTime.now().add(const Duration(seconds: 60)),
  );

  @override
  Future<CaseToken> confirmCode(String code) async => CaseToken(
    value: 'tok',
    expiresAt: DateTime.now().add(const Duration(minutes: 10)),
  );

  @override
  Future<String> createCase(
    CaseData data,
    String caseToken, {
    String lang = 'es',
  }) {
    creates++;
    return createGate?.future ?? Future.value('case-1');
  }
}

CaseRecord _record() => CaseRecord(
  caseId: 'c1',
  ownerSub: 'owner',
  status: 'ACTIVO',
  data: CaseData(
    fullName: 'Ana',
    age: 10,
    gender: 'F',
    lastSeenAt: DateTime.utc(2025, 1, 1, 12),
    lat: 1,
    lon: 2,
    address: 'Calle 1',
    clothing: 'Rojo',
    contact: const ComplainantContact(
      fullName: 'Mama',
      phone: '+50212345678',
      email: 'm@x.com',
    ),
  ),
  createdAt: DateTime.utc(2025, 1, 1),
  updatedAt: DateTime.utc(2025, 1, 1),
);

class _CasesRepo implements CasesRepository {
  Completer<CaseRecord>? updateGate;
  int updates = 0;

  @override
  Future<List<CaseRecord>> list({String? status, int limit = 50}) async => [
    _record(),
  ];

  @override
  Future<CaseRecord> get(String caseId) async => _record();

  @override
  Future<List<HistoryEntry>> history(String caseId) async => [];

  @override
  Future<CaseRecord> update(String caseId, CaseData data) {
    updates++;
    return updateGate?.future ?? Future.value(_record());
  }

  @override
  Future<CaseRecord> changeStatus(String caseId, String s, String note) async =>
      _record();
}

const _owner = Viewer(
  sub: 'owner',
  groups: {ProfileGroup.denunciante},
  whatsappVerified: true,
);

// ---------------------------------------------------------------------------
// Screen harnesses
// ---------------------------------------------------------------------------

late SightingFormBloc _sightingBloc;
late MediaUploadBloc _mediaBloc;

Widget _sightingScreen(_SightingsRepo repo) {
  _sightingBloc = SightingFormBloc(
    repository: repo,
    caseId: 'c1',
    clock: () => DateTime.utc(2025, 1, 1),
  );
  _mediaBloc = MediaUploadBloc(
    uploader: _MockUploader(),
    kind: MediaKind.sighting,
  );
  addTearDown(() {
    _sightingBloc.close();
    _mediaBloc.close();
  });
  return MultiBlocProvider(
    providers: [
      BlocProvider<SightingFormBloc>.value(value: _sightingBloc),
      BlocProvider<MediaUploadBloc>.value(value: _mediaBloc),
    ],
    child: SightingFormScreen(
      browserLocation: () async => null,
      mediaPicker: ({required bool multiple}) async => const [],
    ),
  );
}

Widget _caseEditScreen(_CasesRepo repo) => BlocProvider(
  create: (_) =>
      CaseDetailBloc(repo, _owner)..add(const CaseDetailOpened('c1')),
  child: CaseEditScreen(record: _record()),
);

Widget _caseFormScreen(_CaseRegRepo repo) =>
    CaseRegistrationScreen(repository: repo, viewer: _owner);

/// Walks the code step of the case form so the form itself is shown.
Future<void> _obtainCaseToken(WidgetTester tester) async {
  await tester.tap(_keyed('case-code-request'));
  await _pumpFrames(tester);
  await tester.enterText(_keyed('case-code-input'), '123456');
  await tester.tap(_keyed('case-code-submit'));
  await _pumpFrames(tester);
  expect(_keyed('case-fullName'), findsOneWidget);
}

Future<void> _fillCaseForm(WidgetTester tester) async {
  final values = <String, String>{
    'fullName': 'Ana Perez',
    'age': '30',
    'gender': 'F',
    'lastSeenAt': '2020-01-01 10:00',
    'lat': '4.6',
    'lon': '-74.0',
    'address': 'Calle 1',
    'clothing': 'Red coat',
    'contactFullName': 'Maria',
    'contactPhone': '+573001112233',
    'contactEmail': 'm@example.com',
  };
  for (final e in values.entries) {
    await _type(tester, _keyed('case-${e.key}'), e.value);
  }
}

const _tall = Size(360, 6000);

void main() {
  // -------------------------------------------------------------------------
  group('AppFormField', () {
    testInBothThemes(
      'error is shown under the input, in the error color and announced',
      () => Form(
        autovalidateMode: AutovalidateMode.always,
        child: AppFormField(label: 'Correo', validator: (_) => 'Campo invalido'),
      ),
      verify: (tester, theme) async {
        final handle = tester.ensureSemantics();
        await tester.pump();
        final scheme = _themeOf(tester, find.byType(AppFormField)).colorScheme;
        final error = find.text('Campo invalido');
        expect(error, findsOneWidget);
        expect(
          tester.getTopLeft(error).dy,
          greaterThan(
            tester.getBottomLeft(find.byType(EditableText)).dy - 1,
          ),
        );
        expect(tester.widget<Text>(error).style?.color, scheme.error);
        expect(_inLiveRegion(tester, error), isTrue);
        handle.dispose();
      },
    );

    testInBothThemes(
      'focus ring comes from AppTokens through the theme',
      () => const Form(child: AppFormField(label: 'Correo')),
      verify: (tester, theme) async {
        final data = _themeOf(tester, find.byType(AppFormField));
        final tokens = data.extension<AppTokens>()!;
        final focused = data.inputDecorationTheme.focusedBorder!;
        expect(focused.borderSide.color, tokens.focusRing);
        expect(focused.borderSide.width, greaterThanOrEqualTo(2));
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        expect(_hasFocus(tester, find.byType(AppFormField)), isTrue);
        final decorator = tester.widget<InputDecorator>(
          find.byType(InputDecorator),
        );
        expect(decorator.isFocused, isTrue);
      },
    );
  });

  // -------------------------------------------------------------------------
  group('Sighting form', () {
    testInBothThemes(
      'first invalid field gets focus after submit and moves on correction',
      () => _sightingScreen(_SightingsRepo()),
      verify: (tester, theme) async {
        final l = AppLocalizations.of(
          tester.element(find.byType(SightingFormScreen)),
        )!;
        final lat = find.widgetWithText(TextFormField, l.sightingsLat);
        final lon = find.widgetWithText(TextFormField, l.sightingsLon);
        final desc = find.widgetWithText(
          TextFormField,
          l.sightingsDescription,
        );

        await tester.tap(_sightingSubmit);
        await _pumpFrames(tester);
        expect(find.text(l.sightingsErrRequired), findsWidgets);
        expect(_hasFocus(tester, lat), isTrue);

        await _type(tester, lat, '14.6');
        await _type(tester, lon, '-90.5');
        await tester.tap(_sightingSubmit);
        await _pumpFrames(tester);
        expect(_hasFocus(tester, desc), isTrue);
        expect(_hasFocus(tester, lat), isFalse);
        await _disposeTree(tester);
      },
    );

    testInBothThemes(
      'submit focuses the first invalid field again when errors are unchanged',
      () => _sightingScreen(_SightingsRepo()),
      verify: (tester, theme) async {
        final l = AppLocalizations.of(
          tester.element(find.byType(SightingFormScreen)),
        )!;
        final lat = find.widgetWithText(TextFormField, l.sightingsLat);
        final desc = find.widgetWithText(
          TextFormField,
          l.sightingsDescription,
        );
        await tester.tap(_sightingSubmit);
        await _pumpFrames(tester);
        expect(_hasFocus(tester, lat), isTrue);

        // The user moves to another field, then submits again unchanged.
        _focusOf(tester, desc).requestFocus();
        await tester.pump();
        expect(_hasFocus(tester, desc), isTrue);
        await tester.tap(_sightingSubmit);
        await _pumpFrames(tester);
        expect(_hasFocus(tester, lat), isTrue);
        await _disposeTree(tester);
      },
    );

    testInBothThemes(
      'submit is disabled with a spinner while sending',
      () => _sightingScreen(
        _SightingsRepo(createGate: _gate = Completer<String>()),
      ),
      verify: (tester, theme) async {
        final l = AppLocalizations.of(
          tester.element(find.byType(SightingFormScreen)),
        )!;
        await _type(
          tester,
          find.widgetWithText(TextFormField, l.sightingsLat),
          '14.6',
        );
        await _type(
          tester,
          find.widgetWithText(TextFormField, l.sightingsLon),
          '-90.5',
        );
        await _type(
          tester,
          find.widgetWithText(TextFormField, l.sightingsDescription),
          'Lo vi cerca del mercado',
        );
        await _type(
          tester,
          find.widgetWithText(TextFormField, l.sightingsReporterEmail),
          'ana@example.com',
        );
        await _type(
          tester,
          find.widgetWithText(TextFormField, l.sightingsReporterPhone),
          '+50255512345',
        );
        _sightingBloc.add(const MediaAdded(<String>['k1']));
        await tester.pump();

        final button = _sightingSubmit;
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await tester.tap(button);
        await _pumpFrames(tester);

        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        expect(
          find.descendant(
            of: button,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: button, matching: find.text(l.sightingsSubmit)),
          findsNothing,
        );
        _expectDisabledFromTheme(tester, button);

        _gate.complete('sid-9');
        await _pumpFrames(tester);
        expect(find.text(l.sightingsConfirmTitle), findsOneWidget);
        await _disposeTree(tester);
      },
    );
  });

  // -------------------------------------------------------------------------
  group('Case edit form', () {
    testInBothThemes(
      'first invalid field gets focus after submit and moves on correction',
      () => _caseEditScreen(_CasesRepo()),
      size: _tall,
      verify: (tester, theme) async {
        await _type(tester, _keyed('edit-fullName'), '');
        await tester.tap(_keyed('edit-submit'));
        await _pumpFrames(tester);
        expect(_hasFocus(tester, _keyed('edit-fullName')), isTrue);

        await _type(tester, _keyed('edit-fullName'), 'Ana Perez');
        await _type(tester, _keyed('edit-age'), '');
        await tester.tap(_keyed('edit-submit'));
        await _pumpFrames(tester);
        expect(_hasFocus(tester, _keyed('edit-age')), isTrue);
        expect(_hasFocus(tester, _keyed('edit-fullName')), isFalse);
        await _disposeTree(tester);
      },
    );

    testInBothThemes(
      'submit is disabled with a spinner while saving',
      () => _caseEditScreen(_CasesRepo()..updateGate = _caseGate = Completer()),
      size: _tall,
      verify: (tester, theme) async {
        final button = _keyed('edit-submit');
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await tester.tap(button);
        await _pumpFrames(tester);

        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        expect(
          find.descendant(
            of: button,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        _expectDisabledFromTheme(tester, button);

        _caseGate.complete(_record());
        await _pumpFrames(tester);
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await _disposeTree(tester);
      },
    );
  });

  // -------------------------------------------------------------------------
  group('Case registration form', () {
    testInBothThemes(
      'first invalid field gets focus after submit and moves on correction',
      () => _caseFormScreen(_CaseRegRepo()),
      size: _tall,
      settle: false,
      verify: (tester, theme) async {
        await _obtainCaseToken(tester);
        await tester.tap(_keyed('case-form-submit'));
        await _pumpFrames(tester);
        expect(_hasFocus(tester, _keyed('case-fullName')), isTrue);

        await _type(tester, _keyed('case-fullName'), 'Ana Perez');
        await tester.tap(_keyed('case-form-submit'));
        await _pumpFrames(tester);
        expect(_hasFocus(tester, _keyed('case-age')), isTrue);
        expect(_hasFocus(tester, _keyed('case-fullName')), isFalse);
        await _disposeTree(tester);
      },
    );

    testInBothThemes(
      'submit is disabled with progress while sending',
      () => _caseFormScreen(_CaseRegRepo()..createGate = _createGate = Completer()),
      size: _tall,
      settle: false,
      verify: (tester, theme) async {
        await _obtainCaseToken(tester);
        await _fillCaseForm(tester);
        final button = _keyed('case-form-submit');
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await tester.tap(button);
        await _pumpFrames(tester);

        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        // The form's own progress bar has a key; the sending bar has none.
        expect(
          find.byWidgetPredicate(
            (w) => w is LinearProgressIndicator && w.key == null,
          ),
          findsOneWidget,
        );
        _expectDisabledFromTheme(tester, button);

        _createGate.completeError(const UnknownFailure());
        await _pumpFrames(tester);
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await _disposeTree(tester);
      },
    );
  });

  // -------------------------------------------------------------------------
  group('Loading, error and empty states', () {
    testInBothThemes(
      'skeleton is shown while the list loads, with token colors',
      () => _sightingList(_SightingsRepo()..listGate = Completer()),
      settle: false,
      verify: (tester, theme) async {
        await tester.pump();
        expect(find.byType(AppSkeletonList), findsOneWidget);
        expect(find.byType(SkeletonBox), findsNWidgets(2));
        final tokens = _themeOf(
          tester,
          find.byType(AppSkeletonList),
        ).extension<AppTokens>()!;
        final first = tester.widget<Container>(
          find
              .descendant(
                of: find.byType(SkeletonBox),
                matching: find.byType(Container),
              )
              .first,
        );
        final color = (first.decoration! as BoxDecoration).color!;
        // The shimmer lerps between the two token tones.
        final lo = <double>[tokens.skeletonBase.r, tokens.skeletonHighlight.r];
        lo.sort();
        expect(color.r, inInclusiveRange(lo.first - 0.01, lo.last + 0.01));
        await _disposeTree(tester);
      },
    );

    testInBothThemes(
      'error state retry repeats the request and shows the result',
      () => _sightingList(
        _SightingsRepo()
          ..listOutcomes.addAll([
            const UnknownFailure(),
            <Sighting>[],
          ]),
      ),
      verify: (tester, theme) async {
        final l = AppLocalizations.of(
          tester.element(find.byType(SightingListView)),
        )!;
        final repo = _listRepo;
        expect(repo.lists, 1);
        expect(find.text(l.sightingsLoadFailed), findsOneWidget);
        final scheme = _themeOf(tester, find.byType(SightingListView)).colorScheme;
        expect(
          tester
              .widget<Icon>(find.byIcon(Icons.error_outline))
              .color,
          scheme.error,
        );

        await tester.tap(find.text(l.actionRetry));
        await tester.pumpAndSettle();
        expect(repo.lists, 2);
        expect(find.text(l.sightingsLoadFailed), findsNothing);
        expect(find.text(l.sightingsEmpty), findsOneWidget);
        await _disposeTree(tester);
      },
    );

    testInBothThemes(
      'empty state shows icon and title in theme colors',
      () => const EmptyStateView(
        title: 'Sin avistamientos',
        icon: Icons.search_off,
      ),
      verify: (tester, theme) async {
        final data = _themeOf(tester, find.byType(EmptyStateView));
        expect(find.text('Sin avistamientos'), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.search_off)).color,
          data.colorScheme.onSurfaceVariant,
        );
        expect(
          tester.widget<Text>(find.text('Sin avistamientos')).style?.color,
          data.extension<AppTokens>()!.subtitle.color,
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('Success snackbar', () {
    testInBothThemes(
      'showFeedbackSnackBar shows a live-region notice for 3 to 5 seconds',
      () => Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showFeedbackSnackBar(ScaffoldMessenger.of(context), 'Guardado'),
          child: const Text('go'),
        ),
      ),
      verify: (tester, theme) async {
        final handle = tester.ensureSemantics();
        await tester.tap(find.text('go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final bar = find.byType(SnackBar);
        expect(bar, findsOneWidget);
        expect(find.text('Guardado'), findsOneWidget);
        final snack = tester.widget<SnackBar>(bar);
        expect(snack.duration.inMilliseconds, inInclusiveRange(3000, 5000));
        expect(_inLiveRegion(tester, find.text('Guardado')), isTrue);

        final data = _themeOf(tester, bar);
        final material = tester.widget<Material>(
          find.descendant(of: bar, matching: find.byType(Material)).first,
        );
        expect(material.color, data.snackBarTheme.backgroundColor);

        await tester.pump(snack.duration);
        await tester.pumpAndSettle();
        expect(find.text('Guardado'), findsNothing);
        handle.dispose();
      },
    );

    testInBothThemes(
      'a new notice replaces the current one',
      () => Builder(
        builder: (context) => TextButton(
          onPressed: () {
            final m = ScaffoldMessenger.of(context);
            showFeedbackSnackBar(m, 'Uno');
            showFeedbackSnackBar(m, 'Dos');
          },
          child: const Text('go'),
        ),
      ),
      verify: (tester, theme) async {
        await tester.tap(find.text('go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Dos'), findsOneWidget);
        expect(find.text('Uno'), findsNothing);
        await tester.pump(kFeedbackDuration);
        await tester.pumpAndSettle();
      },
    );
  });
}

late Completer<String> _gate;
late Completer<CaseRecord> _caseGate;
late Completer<String> _createGate;
late _SightingsRepo _listRepo;

FocusNode _focusOf(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    )
    .focusNode;

Widget _sightingList(_SightingsRepo repo) {
  _listRepo = repo;
  return BlocProvider(
    create: (_) =>
        SightingListBloc(repository: repo, caseId: 'c1')..add(const Loaded()),
    child: const SingleChildScrollView(child: SightingListView()),
  );
}

/// The sighting submit button: in compact width it sits in the bottom bar,
/// after the media section's own button in tree order.
Finder get _sightingSubmit => find.byType(FilledButton).last;

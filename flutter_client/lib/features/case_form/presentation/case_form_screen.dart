import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/domain/reducers.dart' show contactPrefill;
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/core/validation/case_form_validator.dart';
import 'package:belen_star/features/case_form/bloc/case_form_bloc.dart';
import 'package:belen_star/features/case_form/bloc/case_verification_bloc.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/case_form/presentation/case_code_step.dart';
import 'package:belen_star/features/case_form/presentation/location_picker.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:belen_star/features/onboarding/presentation/onboarding_messages.dart'
    show formatCountdown;

/// Create-case action. Rendered only when [canCreateCase] holds for [viewer]
/// (Req 10.1, 10.2); otherwise it is an empty box.
class CreateCaseButton extends StatelessWidget {
  const CreateCaseButton({super.key, required this.viewer});

  final Viewer viewer;

  @override
  Widget build(BuildContext context) {
    if (!canCreateCase(viewer)) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return FilledButton.icon(
      key: const Key('create-case-action'),
      onPressed: () => context.go(const AppRoute.caseNew().location),
      icon: const Icon(Icons.add),
      label: Text(l10n.caseFormCreateAction),
    );
  }
}

/// Case registration flow: code step, then the case form (Req 10).
/// Provides its own [CaseVerificationBloc] and [CaseFormBloc].
class CaseRegistrationScreen extends StatelessWidget {
  const CaseRegistrationScreen({
    super.key,
    required this.repository,
    required this.viewer,
    this.profile,
    this.clock,
  });

  final CaseRegistrationRepository repository;
  final Viewer viewer;

  /// Source of the Complainant_Contact prefill (Req 10.9).
  final UserProfile? profile;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!canCreateCase(viewer)) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.caseFormTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.caseFormNotAllowed,
              key: const Key('case-form-not-allowed'),
            ),
          ),
        ),
      );
    }
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              CaseVerificationBloc(repository: repository, clock: clock),
        ),
        BlocProvider(
          create: (c) => CaseFormBloc(
            repository: repository,
            clock: clock,
            languageCode: () => Localizations.localeOf(c).languageCode,
          ),
        ),
      ],
      child: _CaseRegistrationView(profile: profile),
    );
  }
}

class _CaseRegistrationView extends StatefulWidget {
  const _CaseRegistrationView({this.profile});

  final UserProfile? profile;

  @override
  State<_CaseRegistrationView> createState() => _CaseRegistrationViewState();
}

const _textKeys = <String>[
  'fullName',
  'nicknames',
  'age',
  'birthDate',
  'gender',
  'nationality',
  'languages',
  'heightCm',
  'build',
  'hair',
  'facialFeatures',
  'skinTone',
  'distinguishingMarks',
  'lastSeenAt',
  'lat',
  'lon',
  'address',
  'clothing',
  'circumstances',
  'medicationDetails',
  'physicalDisabilities',
  'cognitiveConditions',
  'notes',
  'officialCaseNumber',
  'contactFullName',
  'contactPhone',
  'contactEmail',
];

class _CaseRegistrationViewState extends State<_CaseRegistrationView> {
  late final Map<String, TextEditingController> _c;
  late final Map<String, FocusNode> _focus;
  bool _urgent = false;
  String _police = 'NO_REPORTADO';
  String _country = defaultCountryCode;

  @override
  void initState() {
    super.initState();
    _c = {for (final k in _textKeys) k: TextEditingController()};
    _focus = {for (final k in _textKeys) k: FocusNode()};
    final p = widget.profile;
    if (p != null) {
      final contact = contactPrefill(p.toJson());
      _c['contactFullName']!.text = '${contact['fullName'] ?? ''}';
      _c['contactPhone']!.text = '${contact['phone'] ?? ''}';
      _c['contactEmail']!.text = '${contact['email'] ?? ''}';
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  LatLng? get _selected {
    final lat = double.tryParse(_c['lat']!.text.trim());
    final lon = double.tryParse(_c['lon']!.text.trim());
    if (lat == null || lon == null) return null;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
    return LatLng(lat, lon);
  }

  void _submit() {
    final bloc = context.read<CaseFormBloc>();
    final before = bloc.state;
    bloc.add(
      CaseFormSubmitted({
        for (final e in _c.entries) e.key: e.value.text,
        'policeReportStatus': _police,
        'country': _country,
      }, urgentMedication: _urgent),
    );
    // The same errors again produce no new state, so the listener does not
    // fire; focus the first invalid field here in that case.
    if (before.fieldErrors.isEmpty && before.serverErrors.isEmpty) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && identical(bloc.state, before)) {
          _focusFirstInvalid(before);
        }
      })
      ..scheduleFrame();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 100),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (time == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(
      () => _c['lastSeenAt']!.text =
          '${date.year}-${two(date.month)}-${two(date.day)} ${two(time.hour)}:${two(time.minute)}',
    );
  }

  static const _sections = <List<String>>[
    [
      'fullName',
      'nicknames',
      'age',
      'birthDate',
      'gender',
      'nationality',
      'languages',
    ],
    [
      'heightCm',
      'build',
      'hair',
      'facialFeatures',
      'skinTone',
      'distinguishingMarks',
    ],
    ['lastSeenAt', 'clothing', 'circumstances'],
    ['lat', 'lon', 'address'],
    [
      'medicationDetails',
      'physicalDisabilities',
      'cognitiveConditions',
      'notes',
    ],
    ['officialCaseNumber'],
    ['contactFullName', 'contactPhone', 'contactEmail'],
  ];

  /// Moves focus to the first field (in form order) that has an error.
  void _focusFirstInvalid(CaseFormState s) {
    for (final k in _textKeys) {
      final hasError =
          s.fieldErrors.containsKey(k) ||
          s.serverErrors.keys.any((e) => e == k || e.endsWith('.$k'));
      if (hasError) {
        _focus[k]!.requestFocus();
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final compact =
        Breakpoint.of(MediaQuery.sizeOf(context).width) == Breakpoint.compact;
    return MultiBlocListener(
      listeners: [
        BlocListener<CaseVerificationBloc, CaseVerificationState>(
          listenWhen: (a, b) => a.token != b.token && b.token != null,
          listener: (context, s) =>
              context.read<CaseFormBloc>().add(CaseTokenReceived(s.token!)),
        ),
        BlocListener<CaseFormBloc, CaseFormState>(
          listenWhen: (a, b) =>
              a.noticeId != b.noticeId || (!a.created && b.created),
          listener: (context, s) {
            if (s.created) {
              final id = s.createdCaseId ?? '';
              context.go(AppRoute.caseMedia(id).location);
            } else {
              // Token discarded: start again at the code request step.
              context.read<CaseVerificationBloc>().add(
                const CaseVerificationReset(),
              );
            }
          },
        ),
        BlocListener<CaseFormBloc, CaseFormState>(
          listenWhen: (a, b) =>
              (a.fieldErrors != b.fieldErrors && b.fieldErrors.isNotEmpty) ||
              (a.serverErrors != b.serverErrors && b.serverErrors.isNotEmpty),
          listener: (context, s) => _focusFirstInvalid(s),
        ),
      ],
      child: BlocBuilder<CaseFormBloc, CaseFormState>(
        builder: (context, s) => Scaffold(
          appBar: AppBar(title: Text(l10n.caseFormTitle)),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: AppTokens.padding16,
                children: s.needsCode
                    ? [CaseCodeStep(notice: s.notice)]
                    : _formChildren(context, l10n, s, compact),
              ),
            ),
          ),
          bottomNavigationBar: !s.needsCode && compact
              ? _ActionBar(
                  submitting: s.submitting,
                  label: l10n.caseFormSubmit,
                  onSubmit: _submit,
                )
              : null,
        ),
      ),
    );
  }

  /// Error text for [key] from client validation or from an API 400.
  String? _error(AppLocalizations l10n, CaseFormState s, String key) {
    final code = s.fieldErrors[key];
    if (code != null) return validationMessage(l10n, code);
    for (final e in s.serverErrors.entries) {
      if (e.key == key || e.key.endsWith('.$key')) return e.value;
    }
    return null;
  }

  Widget _field(
    AppLocalizations l10n,
    CaseFormState s,
    String key,
    String label, {
    int maxLines = 1,
    TextInputType? type,
    ValueChanged<String>? onChanged,
    Widget? suffix,
  }) {
    final error = _error(l10n, s, key);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        vertical: AppTokens.space8,
      ),
      child: AppFormField(
        key: Key('case-$key'),
        controller: _c[key],
        focusNode: _focus[key],
        label: label,
        minLines: 1,
        maxLines: maxLines,
        keyboardType: type,
        onChanged: onChanged,
        suffixIcon: suffix,
        // Errors come from the bloc (client validation or API 400).
        autovalidateMode: AutovalidateMode.always,
        validator: (_) => error,
      ),
    );
  }

  /// Two columns at the expanded breakpoint, one column otherwise.
  Widget _pair(bool wide, Widget a, Widget b) => wide
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: AppTokens.space16),
            Expanded(child: b),
          ],
        )
      : Column(children: [a, b]);

  Widget _card(String title, List<Widget> children) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: AppTokens.space16),
    child: BorderedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: title),
          const SizedBox(height: AppTokens.space8),
          ...children,
        ],
      ),
    ),
  );

  Widget _progress(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    return ListenableBuilder(
      listenable: Listenable.merge(_c.values.toList()),
      builder: (context, _) {
        final done = _sections
            .where((keys) => keys.any((k) => _c[k]!.text.trim().isNotEmpty))
            .length;
        final total = _sections.length;
        return Padding(
          padding: const EdgeInsetsDirectional.only(bottom: AppTokens.space16),
          child: Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: AppTokens.radius6,
                  child: LinearProgressIndicator(
                    key: const Key('case-form-progress'),
                    value: done / total,
                    minHeight: 6,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space12),
              Text('$done/$total', style: tokens.caption),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _formChildren(
    BuildContext context,
    AppLocalizations l10n,
    CaseFormState s,
    bool compact,
  ) {
    const coord = TextInputType.numberWithOptions(decimal: true, signed: true);
    final wide =
        Breakpoint.of(MediaQuery.sizeOf(context).width) == Breakpoint.expanded;
    final expiresAt = s.tokenExpiresAt;
    final unmatched = [
      for (final e in s.serverErrors.entries)
        if (!_textKeys.any((k) => e.key == k || e.key.endsWith('.$k')))
          '${e.key}: ${e.value}',
    ];
    return [
      if (expiresAt != null) _TokenCountdown(expiresAt: expiresAt),
      if (s.failure != null)
        _FormBanner(
          key: const Key('case-form-failure'),
          text: s.failure!.message,
        ),
      if (s.serverErrors.isNotEmpty)
        _FormBanner(
          key: const Key('case-form-server-errors'),
          text: [l10n.caseFormServerErrors, ...unmatched].join('\n'),
        ),
      _progress(context),
      _card(l10n.caseFormSectionPerson, [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            vertical: AppTokens.space8,
          ),
          child: DropdownButtonFormField<String>(
            key: const Key('case-country'),
            iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
            initialValue: _country,
            decoration: InputDecoration(labelText: l10n.caseFormCountryLabel),
            items: [
              for (final o in countryOptions)
                DropdownMenuItem(value: o.code, child: Text(o.nameOf(l10n))),
            ],
            onChanged: (v) => setState(() => _country = v ?? _country),
          ),
        ),
        _field(l10n, s, 'fullName', l10n.casesFieldFullName),
        _pair(
          wide,
          _field(l10n, s, 'nicknames', l10n.casesFieldNicknames),
          _field(
            l10n,
            s,
            'age',
            l10n.casesFieldAge,
            type: TextInputType.number,
          ),
        ),
        _pair(
          wide,
          _field(l10n, s, 'birthDate', l10n.casesFieldBirthDate),
          _field(l10n, s, 'gender', l10n.casesFieldGender),
        ),
        _pair(
          wide,
          _field(l10n, s, 'nationality', l10n.casesFieldNationality),
          _field(l10n, s, 'languages', l10n.casesFieldLanguages),
        ),
      ]),
      _card(l10n.caseFormSectionPhysical, [
        _pair(
          wide,
          _field(
            l10n,
            s,
            'heightCm',
            l10n.casesFieldHeight,
            type: TextInputType.number,
          ),
          _field(l10n, s, 'build', l10n.casesFieldBuild),
        ),
        _pair(
          wide,
          _field(l10n, s, 'hair', l10n.casesFieldHair),
          _field(l10n, s, 'skinTone', l10n.casesFieldSkinTone),
        ),
        _field(l10n, s, 'facialFeatures', l10n.casesFieldFacialFeatures),
        _field(
          l10n,
          s,
          'distinguishingMarks',
          l10n.casesFieldDistinguishingMarks,
        ),
      ]),
      _card(l10n.caseFormSectionDisappearance, [
        _field(
          l10n,
          s,
          'lastSeenAt',
          l10n.casesFieldLastSeenAt,
          suffix: IconButton(
            key: const Key('case-pick-datetime'),
            tooltip: l10n.caseFormPickDateTime,
            icon: const Icon(Icons.event),
            onPressed: _pickDateTime,
          ),
        ),
        _field(l10n, s, 'clothing', l10n.casesFieldClothing, maxLines: 3),
        _field(
          l10n,
          s,
          'circumstances',
          l10n.casesFieldCircumstances,
          maxLines: 4,
        ),
      ]),
      // The map spans the full card width (no inner padding) so it keeps
      // its previous width.
      Padding(
        padding: const EdgeInsetsDirectional.only(bottom: AppTokens.space16),
        child: BorderedCard(
          padding: EdgeInsetsDirectional.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: AppTokens.padding16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(title: l10n.caseFormLocationTitle),
                    const SizedBox(height: AppTokens.space8),
                    Text(l10n.caseFormLocationHint),
                  ],
                ),
              ),
              LocationPicker(
                selected: _selected,
                onPicked: (p) => setState(() {
                  _c['lat']!.text = p.latitude.toStringAsFixed(6);
                  _c['lon']!.text = p.longitude.toStringAsFixed(6);
                }),
              ),
              Padding(
                padding: AppTokens.padding16,
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _field(
                            l10n,
                            s,
                            'lat',
                            l10n.casesFieldLatitude,
                            type: coord,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: AppTokens.space12),
                        Expanded(
                          child: _field(
                            l10n,
                            s,
                            'lon',
                            l10n.casesFieldLongitude,
                            type: coord,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    _field(l10n, s, 'address', l10n.casesFieldAddress),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      _card(l10n.caseFormSectionMedical, [
        SwitchListTile(
          key: const Key('case-urgentMedication'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.casesFieldUrgentMedication),
          value: _urgent,
          onChanged: (v) => setState(() => _urgent = v),
        ),
        _field(
          l10n,
          s,
          'medicationDetails',
          l10n.casesFieldMedicationDetails,
          maxLines: 3,
        ),
        _field(
          l10n,
          s,
          'physicalDisabilities',
          l10n.casesFieldPhysicalDisabilities,
          maxLines: 3,
        ),
        _field(
          l10n,
          s,
          'cognitiveConditions',
          l10n.casesFieldCognitiveConditions,
          maxLines: 3,
        ),
        _field(l10n, s, 'notes', l10n.casesFieldNotes, maxLines: 4),
      ]),
      _card(l10n.caseFormSectionLegal, [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            vertical: AppTokens.space8,
          ),
          child: DropdownButtonFormField<String>(
            key: const Key('case-policeReportStatus'),
            iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
            initialValue: _police,
            decoration: InputDecoration(
              labelText: l10n.casesFieldPoliceReportStatus,
            ),
            items: [
              for (final p in policeReportStatuses)
                DropdownMenuItem(
                  value: p,
                  child: Text(policeStatusLabel(l10n, p)),
                ),
            ],
            onChanged: (v) => setState(() => _police = v ?? _police),
          ),
        ),
        _field(
          l10n,
          s,
          'officialCaseNumber',
          l10n.casesFieldOfficialCaseNumber,
        ),
      ]),
      _card(l10n.caseFormSectionContact, [
        _field(l10n, s, 'contactFullName', l10n.casesFieldContactName),
        _pair(
          wide,
          _field(
            l10n,
            s,
            'contactPhone',
            l10n.casesFieldContactPhone,
            type: TextInputType.phone,
          ),
          _field(
            l10n,
            s,
            'contactEmail',
            l10n.casesFieldContactEmail,
            type: TextInputType.emailAddress,
          ),
        ),
      ]),
      if (!compact)
        _ActionBar(
          submitting: s.submitting,
          label: l10n.caseFormSubmit,
          onSubmit: _submit,
          bar: false,
        )
      else
        const SizedBox(height: AppTokens.space16),
    ];
  }
}

/// Submit action with progress while sending. In compact width it is the
/// fixed bottom bar; otherwise it sits at the end of the form.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.submitting,
    required this.label,
    required this.onSubmit,
    this.bar = true,
  });

  final bool submitting;
  final String label;
  final VoidCallback onSubmit;
  final bool bar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (submitting)
          const Padding(
            padding: EdgeInsetsDirectional.only(bottom: AppTokens.space8),
            child: LinearProgressIndicator(),
          ),
        Align(
          alignment: bar
              ? AlignmentDirectional.center
              : AlignmentDirectional.centerEnd,
          child: FilledButton(
            key: const Key('case-form-submit'),
            onPressed: submitting ? null : onSubmit,
            child: Text(label),
          ),
        ),
      ],
    );
    if (!bar) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: tokens.hairlineBorder)),
      ),
      child: SafeArea(
        child: Padding(padding: AppTokens.padding12, child: content),
      ),
    );
  }
}

class _FormBanner extends StatelessWidget {
  const _FormBanner({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text),
    ),
  );
}

/// Remaining validity of the Case_Token, refreshed every second.
class _TokenCountdown extends StatelessWidget {
  const _TokenCountdown({required this.expiresAt});

  final DateTime expiresAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StreamBuilder<int>(
      stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
      builder: (context, _) {
        final left = expiresAt.toUtc().difference(DateTime.now().toUtc());
        final secs = left.isNegative ? 0 : left.inSeconds;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            l10n.caseFormVerified(formatCountdown(secs)),
            key: const Key('case-form-token-countdown'),
          ),
        );
      },
    );
  }
}

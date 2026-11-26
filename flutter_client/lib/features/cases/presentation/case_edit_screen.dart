import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/core/validation/case_form_validator.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

List<String> _splitList(String text) => [
      for (final p in text.split(','))
        if (p.trim().isNotEmpty) p.trim(),
    ];

/// Parses `YYYY-MM-DD HH:mm` as a local time; null when malformed.
DateTime? parseLocalDateTime(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  return DateTime.tryParse(t.replaceFirst(' ', 'T'));
}

/// Result of reading the edit form: either errors or the new [CaseData].
class EditFormResult {
  const EditFormResult({this.errors = const {}, this.data});
  final Map<String, String> errors;
  final CaseData? data;
}

/// Pure form reader and validator (Req 11.3). Applies the rules of
/// Requirement 10 criteria 6 to 8 through [validateCaseForm].
EditFormResult readEditForm(Map<String, String> v, bool urgent, DateTime now) {
  String? opt(String k) {
    final t = (v[k] ?? '').trim();
    return t.isEmpty ? null : t;
  }

  final errors = <String, String>{};
  int? intField(String k) {
    final t = (v[k] ?? '').trim();
    if (t.isEmpty) return null;
    final n = int.tryParse(t);
    if (n == null) errors[k] = 'invalidFormat';
    return n;
  }

  double? doubleField(String k) {
    final t = (v[k] ?? '').trim();
    if (t.isEmpty) return null;
    final n = double.tryParse(t);
    if (n == null) errors[k] = 'invalidFormat';
    return n;
  }

  final age = intField('age');
  final height = intField('heightCm');
  final lat = doubleField('lat');
  final lon = doubleField('lon');
  final seen = parseLocalDateTime(v['lastSeenAt'] ?? '');
  final seenBad = (v['lastSeenAt'] ?? '').trim().isNotEmpty && seen == null;

  final nick = _splitList(v['nicknames'] ?? '');
  final langs = _splitList(v['languages'] ?? '');
  final marks = _splitList(v['distinguishingMarks'] ?? '');

  final input = CaseFormInput(
    fullName: v['fullName'],
    nicknames: nick,
    age: age,
    birthDate: opt('birthDate'),
    gender: v['gender'],
    nationality: opt('nationality'),
    languages: langs,
    heightCm: height,
    build: opt('build'),
    hair: opt('hair'),
    facialFeatures: opt('facialFeatures'),
    skinTone: opt('skinTone'),
    distinguishingMarks: marks.join(', '),
    lastSeenAt: seen,
    lat: lat,
    lon: lon,
    address: v['address'],
    clothing: v['clothing'],
    circumstances: opt('circumstances'),
    urgentMedication: urgent,
    medicationDetails: opt('medicationDetails'),
    physicalDisabilities: opt('physicalDisabilities'),
    cognitiveConditions: opt('cognitiveConditions'),
    notes: opt('notes'),
    policeReportStatus: v['policeReportStatus'],
    officialCaseNumber: opt('officialCaseNumber'),
    contactFullName: v['contactFullName'],
    contactPhone: v['contactPhone'],
    contactEmail: v['contactEmail'],
  );
  final found = validateCaseForm(input, now: now);
  // Parse errors win over "required" for fields the user did type.
  for (final e in errors.entries) {
    found[e.key] = e.value;
  }
  if (seenBad) found['lastSeenAt'] = 'invalidFormat';
  if (found.isNotEmpty) return EditFormResult(errors: found);

  return EditFormResult(
    data: CaseData(
      fullName: v['fullName']!.trim(),
      nicknames: nick,
      age: age!,
      birthDate: opt('birthDate'),
      gender: v['gender']!.trim(),
      nationality: opt('nationality'),
      languages: langs,
      heightCm: height,
      build: opt('build'),
      hair: opt('hair'),
      facialFeatures: opt('facialFeatures'),
      skinTone: opt('skinTone'),
      distinguishingMarks: marks,
      lastSeenAt: seen!,
      lat: lat!,
      lon: lon!,
      address: v['address']!.trim(),
      clothing: v['clothing']!.trim(),
      circumstances: opt('circumstances'),
      needsUrgentMedication: urgent,
      medicationDetails: opt('medicationDetails'),
      physicalDisabilities: opt('physicalDisabilities'),
      cognitiveConditions: opt('cognitiveConditions'),
      notes: opt('notes'),
      policeReportStatus: v['policeReportStatus'] ?? 'NO_REPORTADO',
      officialCaseNumber: opt('officialCaseNumber'),
      country: opt('country') ?? defaultCountryCode,
      contact: ComplainantContact(
        fullName: v['contactFullName']!.trim(),
        phone: v['contactPhone']!.trim(),
        email: v['contactEmail']!.trim(),
      ),
    ),
  );
}

/// Edit form of a case. Uses the ambient [CaseDetailBloc]; sends Case_Data
/// keys only through the bloc (Req 11.2). Pops itself after a successful save
/// or when the API says the case can no longer be edited (409).
class CaseEditScreen extends StatefulWidget {
  const CaseEditScreen({super.key, required this.record});

  final CaseRecord record;

  @override
  State<CaseEditScreen> createState() => _CaseEditScreenState();
}

class _CaseEditScreenState extends State<CaseEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  late bool _urgent = widget.record.data.needsUrgentMedication;
  late String _police = widget.record.data.policeReportStatus;
  late String _country = (widget.record.data.country ?? '').isEmpty
      ? defaultCountryCode
      : widget.record.data.country!;
  Map<String, String> _errors = const {};

  @override
  void initState() {
    super.initState();
    final d = widget.record.data;
    String s(Object? v) => v == null ? '' : '$v';
    _c = {
      for (final e in <String, String>{
        'fullName': d.fullName,
        'nicknames': d.nicknames.join(', '),
        'age': s(d.age),
        'birthDate': s(d.birthDate),
        'gender': d.gender,
        'nationality': s(d.nationality),
        'languages': d.languages.join(', '),
        'heightCm': s(d.heightCm),
        'build': s(d.build),
        'hair': s(d.hair),
        'facialFeatures': s(d.facialFeatures),
        'skinTone': s(d.skinTone),
        'distinguishingMarks': d.distinguishingMarks.join(', '),
        'lastSeenAt': formatLocalTime(d.lastSeenAt),
        'lat': s(d.lat),
        'lon': s(d.lon),
        'address': d.address,
        'clothing': d.clothing,
        'circumstances': s(d.circumstances),
        'medicationDetails': s(d.medicationDetails),
        'physicalDisabilities': s(d.physicalDisabilities),
        'cognitiveConditions': s(d.cognitiveConditions),
        'notes': s(d.notes),
        'officialCaseNumber': s(d.officialCaseNumber),
        'contactFullName': d.contact.fullName,
        'contactPhone': d.contact.phone,
        'contactEmail': d.contact.email,
      }.entries)
        e.key: TextEditingController(text: e.value),
    };
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final result = readEditForm(
      {
        for (final e in _c.entries) e.key: e.value.text,
        'policeReportStatus': _police,
        'country': _country,
      },
      _urgent,
      DateTime.now(),
    );
    setState(() => _errors = result.errors);
    if (result.data != null) {
      context.read<CaseDetailBloc>().add(CaseEditSubmitted(result.data!));
    }
  }

  Widget _field(AppLocalizations l10n, String key, String label,
      {int maxLines = 1, TextInputType? type}) {
    final code = _errors[key];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        key: Key('edit-$key'),
        controller: _c[key],
        minLines: 1,
        maxLines: maxLines,
        keyboardType: type,
        decoration: InputDecoration(
          labelText: label,
          errorText: code == null ? null : validationMessage(l10n, code),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocListener<CaseDetailBloc, CaseDetailState>(
      listenWhen: (p, c) => p.noticeId != c.noticeId || p.validation != c.validation,
      listener: (context, state) {
        if (state.validation != null) {
          setState(() => _errors = {..._errors, ...state.validation!});
        }
        if (state.notice == CaseDetailNotice.edited ||
            state.notice == CaseDetailNotice.editConflict) {
          Navigator.of(context).maybePop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.casesEditTitle)),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: DropdownButtonFormField<String>(
                      key: const Key('edit-country'),
                      initialValue: _country,
                      decoration:
                          InputDecoration(labelText: l10n.caseFormCountryLabel),
                      items: [
                        for (final o in countryOptions)
                          DropdownMenuItem(
                              value: o.code, child: Text(o.nameOf(l10n))),
                        // A stored code outside the list stays selectable.
                        if (!countryOptions.any((o) => o.code == _country))
                          DropdownMenuItem(
                              value: _country, child: Text(_country)),
                      ],
                      onChanged: (v) =>
                          setState(() => _country = v ?? _country),
                    ),
                  ),
                  _field(l10n, 'fullName', l10n.casesFieldFullName),
                  _field(l10n, 'nicknames', l10n.casesFieldNicknames),
                  _field(l10n, 'age', l10n.casesFieldAge,
                      type: TextInputType.number),
                  _field(l10n, 'birthDate', l10n.casesFieldBirthDate),
                  _field(l10n, 'gender', l10n.casesFieldGender),
                  _field(l10n, 'nationality', l10n.casesFieldNationality),
                  _field(l10n, 'languages', l10n.casesFieldLanguages),
                  _field(l10n, 'heightCm', l10n.casesFieldHeight,
                      type: TextInputType.number),
                  _field(l10n, 'build', l10n.casesFieldBuild),
                  _field(l10n, 'hair', l10n.casesFieldHair),
                  _field(l10n, 'facialFeatures', l10n.casesFieldFacialFeatures),
                  _field(l10n, 'skinTone', l10n.casesFieldSkinTone),
                  _field(l10n, 'distinguishingMarks',
                      l10n.casesFieldDistinguishingMarks),
                  _field(l10n, 'lastSeenAt', l10n.casesFieldLastSeenAt),
                  _field(l10n, 'lat', l10n.casesFieldLatitude,
                      type: const TextInputType.numberWithOptions(
                          decimal: true, signed: true)),
                  _field(l10n, 'lon', l10n.casesFieldLongitude,
                      type: const TextInputType.numberWithOptions(
                          decimal: true, signed: true)),
                  _field(l10n, 'address', l10n.casesFieldAddress),
                  _field(l10n, 'clothing', l10n.casesFieldClothing,
                      maxLines: 3),
                  _field(l10n, 'circumstances', l10n.casesFieldCircumstances,
                      maxLines: 4),
                  SwitchListTile(
                    key: const Key('edit-urgentMedication'),
                    title: Text(l10n.casesFieldUrgentMedication),
                    value: _urgent,
                    onChanged: (v) => setState(() => _urgent = v),
                  ),
                  _field(l10n, 'medicationDetails',
                      l10n.casesFieldMedicationDetails,
                      maxLines: 3),
                  _field(l10n, 'physicalDisabilities',
                      l10n.casesFieldPhysicalDisabilities,
                      maxLines: 3),
                  _field(l10n, 'cognitiveConditions',
                      l10n.casesFieldCognitiveConditions,
                      maxLines: 3),
                  _field(l10n, 'notes', l10n.casesFieldNotes, maxLines: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: DropdownButtonFormField<String>(
                      key: const Key('edit-policeReportStatus'),
                      initialValue: policeReportStatuses.contains(_police)
                          ? _police
                          : policeReportStatuses.first,
                      decoration: InputDecoration(
                          labelText: l10n.casesFieldPoliceReportStatus),
                      items: [
                        for (final s in policeReportStatuses)
                          DropdownMenuItem(
                              value: s, child: Text(policeStatusLabel(l10n, s)))
                      ],
                      onChanged: (v) => setState(() => _police = v ?? _police),
                    ),
                  ),
                  _field(l10n, 'officialCaseNumber',
                      l10n.casesFieldOfficialCaseNumber),
                  _field(l10n, 'contactFullName', l10n.casesFieldContactName),
                  _field(l10n, 'contactPhone', l10n.casesFieldContactPhone,
                      type: TextInputType.phone),
                  _field(l10n, 'contactEmail', l10n.casesFieldContactEmail,
                      type: TextInputType.emailAddress),
                  const SizedBox(height: 16),
                  BlocBuilder<CaseDetailBloc, CaseDetailState>(
                    buildWhen: (p, c) => p.busy != c.busy,
                    builder: (context, state) => Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                            onPressed: state.busy
                                ? null
                                : () => Navigator.of(context).maybePop(),
                            child: Text(l10n.actionCancel)),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('edit-submit'),
                          onPressed: state.busy ? null : _submit,
                          child: Text(l10n.actionSave),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

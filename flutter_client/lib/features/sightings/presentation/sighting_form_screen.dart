import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/features/sightings/bloc/sighting_form_bloc.dart';
import 'package:belen_star/features/sightings/data/sighting_location.dart';
import 'package:belen_star/features/sightings/presentation/sighting_location_picker.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Localized message of a validator code (Req 13.6).
String sightingFieldError(AppLocalizations l, String code) => switch (code) {
  ValidationCode.required => l.sightingsErrRequired,
  ValidationCode.tooLong => l.sightingsErrTooLong,
  ValidationCode.tooShort => l.sightingsErrTooShort,
  ValidationCode.outOfRange => l.sightingsErrOutOfRange,
  ValidationCode.inFuture => l.sightingsErrInFuture,
  _ => l.sightingsErrInvalid,
};

/// Sighting form of a case (Req 13.1 to 13.6).
///
/// Needs a [SightingFormBloc] and a [MediaUploadBloc] (kind `sighting`) in
/// the widget tree.
class SightingFormScreen extends StatefulWidget {
  const SightingFormScreen({
    super.key,
    this.browserLocation = geolocatorBrowserLocation,
    this.mediaPicker = pickImages,
  });

  final BrowserLocation browserLocation;
  final Future<List<PickedMedia>> Function({required bool multiple})
  mediaPicker;

  @override
  State<SightingFormScreen> createState() => _SightingFormScreenState();
}

class _SightingFormScreenState extends State<SightingFormScreen> {
  final TextEditingController _lat = TextEditingController();
  final TextEditingController _lon = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _seenAt = TextEditingController();
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _name;
  final FocusNode _fLat = FocusNode();
  final FocusNode _fLon = FocusNode();
  final FocusNode _fAddress = FocusNode();
  final FocusNode _fDescription = FocusNode();
  final FocusNode _fSeenAt = FocusNode();
  final FocusNode _fEmail = FocusNode();
  final FocusNode _fPhone = FocusNode();
  final FocusNode _fName = FocusNode();

  @override
  void initState() {
    super.initState();
    final ReporterInfo p = context.read<SightingFormBloc>().prefill;
    _email = TextEditingController(text: p.email);
    _phone = TextEditingController(text: p.phone);
    _name = TextEditingController(text: p.name ?? '');
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _lat,
      _lon,
      _address,
      _description,
      _seenAt,
      _email,
      _phone,
      _name,
    ]) {
      c.dispose();
    }
    for (final FocusNode f in <FocusNode>[
      _fLat,
      _fLon,
      _fAddress,
      _fDescription,
      _fSeenAt,
      _fEmail,
      _fPhone,
      _fName,
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final SightingFormBloc bloc = context.read<SightingFormBloc>();
    final SightingFormState before = bloc.state;
    bloc.add(
      Submitted(
        lat: _lat.text,
        lon: _lon.text,
        address: _address.text,
        description: _description.text,
        seenAt: _seenAt.text,
        reporterEmail: _email.text,
        reporterPhone: _phone.text,
        reporterName: _name.text,
      ),
    );
    // The same errors again produce no new state, so the listener does not
    // fire; focus the first invalid field here in that case.
    if (before.fieldErrors.isEmpty) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && identical(bloc.state, before)) {
          _focusFirstInvalid(before.fieldErrors);
        }
      })
      ..scheduleFrame();
  }

  Widget _field(
    TextEditingController c,
    String label,
    String? error, {
    TextInputType? type,
    int maxLines = 1,
    void Function(String)? onChanged,
    FocusNode? focusNode,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppTokens.space12),
    child: AppFormField(
      controller: c,
      focusNode: focusNode,
      keyboardType: type,
      maxLines: maxLines,
      onChanged: onChanged,
      label: label,
      autovalidateMode: AutovalidateMode.always,
      validator: (_) => error,
    ),
  );

  /// Two columns for short fields from the medium breakpoint up.
  Widget _row(List<Widget> children) {
    final compact =
        Breakpoint.of(MediaQuery.sizeOf(context).width) == Breakpoint.compact;
    if (compact) return Column(children: children);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: AppTokens.space16),
          Expanded(child: children[i]),
        ],
      ],
    );
  }

  Widget _card(List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: AppTokens.space16),
    child: BorderedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _submitButton(AppLocalizations l, bool busy) => FilledButton(
    onPressed: busy ? null : _submit,
    child: busy
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(l.sightingsSubmit),
  );

  /// Focuses the first field with an error after a failed submit.
  void _focusFirstInvalid(Map<String, String> errors) {
    final order = <String, FocusNode>{
      'lat': _fLat,
      'lon': _fLon,
      'address': _fAddress,
      'description': _fDescription,
      'seenAt': _fSeenAt,
      'reporterEmail': _fEmail,
      'reporterPhone': _fPhone,
      'reporterName': _fName,
    };
    for (final e in order.entries) {
      if (errors.containsKey(e.key)) {
        e.value.requestFocus();
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    return MultiBlocListener(
      listeners: <BlocListener<dynamic, dynamic>>[
        BlocListener<MediaUploadBloc, MediaUploadState>(
          listenWhen: (a, b) => a.keys.join('|') != b.keys.join('|'),
          listener: (context, s) =>
              context.read<SightingFormBloc>().add(MediaAdded(s.keys)),
        ),
        BlocListener<SightingFormBloc, SightingFormState>(
          listenWhen: (a, b) =>
              a.fieldErrors != b.fieldErrors && b.fieldErrors.isNotEmpty,
          listener: (context, s) => _focusFirstInvalid(s.fieldErrors),
        ),
      ],
      child: BlocBuilder<SightingFormBloc, SightingFormState>(
        builder: (BuildContext context, SightingFormState s) {
          if (s.status == SightingFormStatus.success) {
            return _Confirmation(sightingId: s.sightingId ?? '');
          }
          String? err(String f) => s.fieldErrors[f] == null
              ? null
              : sightingFieldError(l, s.fieldErrors[f]!);
          final bool busy = s.status == SightingFormStatus.submitting;
          final bool compact =
              Breakpoint.of(MediaQuery.sizeOf(context).width) ==
              Breakpoint.compact;
          final Widget content = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageHeader(title: l.sightingsFormTitle),
              _card(<Widget>[
                SectionHeader(
                  title: l.sightingsLocationSection,
                  padding: const EdgeInsetsDirectional.only(
                    bottom: AppTokens.space8,
                  ),
                ),
                ListenableBuilder(
                  listenable: Listenable.merge(<Listenable>[_lat, _lon]),
                  builder: (context, _) => SightingLocationPicker(
                    lat: parseCoordinate(_lat.text),
                    lon: parseCoordinate(_lon.text),
                    browserLocation: widget.browserLocation,
                    onChanged: (double lat, double lon) {
                      _lat.text = lat.toStringAsFixed(6);
                      _lon.text = lon.toStringAsFixed(6);
                    },
                  ),
                ),
                const SizedBox(height: AppTokens.space12),
                _row(<Widget>[
                  _field(
                    _lat,
                    l.sightingsLat,
                    err('lat'),
                    focusNode: _fLat,
                    type: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                  ),
                  _field(
                    _lon,
                    l.sightingsLon,
                    err('lon'),
                    focusNode: _fLon,
                    type: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                  ),
                ]),
                _field(
                  _address,
                  l.sightingsAddress,
                  err('address'),
                  focusNode: _fAddress,
                ),
              ]),
              _card(<Widget>[
                _field(
                  _description,
                  l.sightingsDescription,
                  err('description'),
                  focusNode: _fDescription,
                  maxLines: 4,
                ),
                _field(
                  _seenAt,
                  l.sightingsSeenAt,
                  err('seenAt'),
                  focusNode: _fSeenAt,
                ),
                _field(
                  _email,
                  l.sightingsReporterEmail,
                  err('reporterEmail'),
                  focusNode: _fEmail,
                  type: TextInputType.emailAddress,
                ),
                _row(<Widget>[
                  _field(
                    _phone,
                    l.sightingsReporterPhone,
                    err('reporterPhone'),
                    focusNode: _fPhone,
                    type: TextInputType.phone,
                  ),
                  _field(
                    _name,
                    l.sightingsReporterName,
                    err('reporterName'),
                    focusNode: _fName,
                  ),
                ]),
              ]),
              _card(<Widget>[
                SectionHeader(
                  title: l.sightingsMediaSection,
                  padding: const EdgeInsetsDirectional.only(
                    bottom: AppTokens.space8,
                  ),
                ),
                MediaUploadSection(picker: widget.mediaPicker),
                if (err('media') != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppTokens.space4),
                    child: Text(
                      s.fieldErrors['media'] == ValidationCode.tooMany
                          ? l.mediaErrorTooMany
                          : l.sightingsMediaRequired,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ]),
              if (s.status == SightingFormStatus.failure)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.space12),
                  child: Text(
                    l.sightingsSubmitFailed,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          );
          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              // Compact with bounded height: fixed bottom action bar.
              // Otherwise the action stays inline at the end.
              final bool bar = compact && box.hasBoundedHeight;
              final Widget scroll = SingleChildScrollView(
                padding: const EdgeInsets.all(AppTokens.space16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[content, if (!bar) _submitButton(l, busy)],
                ),
              );
              if (!bar) return scroll;
              return Column(
                children: <Widget>[
                  Expanded(child: scroll),
                  Material(
                    color: Theme.of(context).colorScheme.surface,
                    elevation: 3,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.all(AppTokens.space12),
                        child: SizedBox(
                          width: double.infinity,
                          child: _submitButton(l, busy),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Confirmation with the returned `sightingId` (Req 13.5).
class _Confirmation extends StatelessWidget {
  const _Confirmation({required this.sightingId});
  final String sightingId;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.check_circle,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              l.sightingsConfirmTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(l.sightingsConfirmBody(sightingId)),
          ],
        ),
      ),
    );
  }
}

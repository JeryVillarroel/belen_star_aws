import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/sighting_models.dart';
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
    super.dispose();
  }

  void _submit() => context.read<SightingFormBloc>().add(Submitted(
        lat: _lat.text,
        lon: _lon.text,
        address: _address.text,
        description: _description.text,
        seenAt: _seenAt.text,
        reporterEmail: _email.text,
        reporterPhone: _phone.text,
        reporterName: _name.text,
      ));

  Widget _field(
    TextEditingController c,
    String label,
    String? error, {
    TextInputType? type,
    int maxLines = 1,
    void Function(String)? onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: type,
          maxLines: maxLines,
          onChanged: onChanged,
          decoration: InputDecoration(labelText: label, errorText: error),
        ),
      );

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
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(l.sightingsFormTitle,
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 16),
                Text(l.sightingsLocationSection,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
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
                const SizedBox(height: 12),
                _field(_lat, l.sightingsLat, err('lat'),
                    type: const TextInputType.numberWithOptions(
                        decimal: true, signed: true)),
                _field(_lon, l.sightingsLon, err('lon'),
                    type: const TextInputType.numberWithOptions(
                        decimal: true, signed: true)),
                _field(_address, l.sightingsAddress, err('address')),
                _field(_description, l.sightingsDescription, err('description'),
                    maxLines: 4),
                _field(_seenAt, l.sightingsSeenAt, err('seenAt')),
                _field(_email, l.sightingsReporterEmail, err('reporterEmail'),
                    type: TextInputType.emailAddress),
                _field(_phone, l.sightingsReporterPhone, err('reporterPhone'),
                    type: TextInputType.phone),
                _field(_name, l.sightingsReporterName, err('reporterName')),
                const SizedBox(height: 8),
                Text(l.sightingsMediaSection,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                MediaUploadSection(picker: widget.mediaPicker),
                if (err('media') != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      s.fieldErrors['media'] == ValidationCode.tooMany
                          ? l.mediaErrorTooMany
                          : l.sightingsMediaRequired,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                if (s.status == SightingFormStatus.failure)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(l.sightingsSubmitFailed,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : _submit,
                  child: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l.sightingsSubmit),
                ),
              ],
            ),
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
            Icon(Icons.check_circle,
                size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(l.sightingsConfirmTitle,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            SelectableText(l.sightingsConfirmBody(sightingId)),
          ],
        ),
      ),
    );
  }
}

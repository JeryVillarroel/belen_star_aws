import '../../l10n/app_localizations.dart';

/// Fixed country list offered by the Country_Filter and the Case_Form.
/// The Cases_Lambda does not own or validate against this list; it only
/// checks the ISO 3166-1 alpha-2 shape.
class CountryOption {
  const CountryOption(this.code, this.nameOf);

  /// ISO 3166-1 alpha-2, e.g. "US".
  final String code;

  /// Resolves the localized country name.
  final String Function(AppLocalizations) nameOf;
}

const String defaultCountryCode = 'US';

/// USA first (default), then the other countries with seeded Info_Content_API
/// contacts (see database/seed/site-content.json).
const List<CountryOption> countryOptions = <CountryOption>[
  CountryOption('US', _nameUS),
  CountryOption('BO', _nameBO),
];

String _nameUS(AppLocalizations l10n) => l10n.countryNameUS;
String _nameBO(AppLocalizations l10n) => l10n.countryNameBO;

/// A code outside [countryOptions] is shown by its own code.
String countryDisplayName(AppLocalizations l10n, String code) {
  for (final o in countryOptions) {
    if (o.code == code) return o.nameOf(l10n);
  }
  return code;
}

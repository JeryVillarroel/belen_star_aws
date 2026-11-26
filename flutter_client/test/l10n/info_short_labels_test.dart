import 'package:belen_star/l10n/app_localizations.dart';
import 'package:belen_star/l10n/app_localizations_en.dart';
import 'package:belen_star/l10n/app_localizations_es.dart';
import 'package:flutter_test/flutter_test.dart';

// Validates: Requirements 8.6, 2.4, 2.5
void main() {
  final locales = <String, AppLocalizations>{
    'es': AppLocalizationsEs(),
    'en': AppLocalizationsEn(),
  };

  final labels = <String, String Function(AppLocalizations)>{
    'infoNavLabel': (l) => l.infoNavLabel,
    'infoNavAbout': (l) => l.infoNavAbout,
    'infoNavGuide': (l) => l.infoNavGuide,
    'infoNavHowItWorks': (l) => l.infoNavHowItWorks,
    'infoNavPrevention': (l) => l.infoNavPrevention,
    'infoNavSafeSharing': (l) => l.infoNavSafeSharing,
    'infoNavResources': (l) => l.infoNavResources,
    'infoNavFaq': (l) => l.infoNavFaq,
    'infoNavContact': (l) => l.infoNavContact,
    'infoNavPrivacy': (l) => l.infoNavPrivacy,
    'infoNavTerms': (l) => l.infoNavTerms,
  };

  for (final locale in locales.entries) {
    group('Short labels (${locale.key})', () {
      for (final label in labels.entries) {
        test('${label.key} is non-empty and <= 20 chars', () {
          final value = label.value(locale.value);
          expect(value.trim(), isNotEmpty);
          expect(value.length, lessThanOrEqualTo(20));
        });
      }
    });
  }
}

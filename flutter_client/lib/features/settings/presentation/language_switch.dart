import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Language selector (es/en) for the navigation area.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final current =
        context.select((SettingsCubit c) => c.state.locale.languageCode);
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: 'es', label: Text(l10n.languageSpanish)),
        ButtonSegment(value: 'en', label: Text(l10n.languageEnglish)),
      ],
      selected: {current},
      onSelectionChanged: (s) =>
          context.read<SettingsCubit>().localeChanged(Locale(s.first)),
    );
  }
}

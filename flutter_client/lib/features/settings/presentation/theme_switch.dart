import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/theme/theme_mode_codec.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Option shown as selected: `light` or `dark`. A stored `system` mode
/// resolves to the platform brightness.
ThemeMode selectedThemeOption(ThemeMode mode, Brightness platform) =>
    ThemeModeCodec.effectiveBrightness(mode, platform) == Brightness.dark
        ? ThemeMode.dark
        : ThemeMode.light;

ThemeMode _currentOption(BuildContext context) {
  final mode = context.select((SettingsCubit c) => c.state.themeMode);
  return selectedThemeOption(mode, MediaQuery.platformBrightnessOf(context));
}

/// Light/Dark segmented selector for the expanded and compact layouts.
class ThemeSwitch extends StatelessWidget {
  const ThemeSwitch({super.key = const Key('theme-switch')});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final current = _currentOption(context);
    return Semantics(
      container: true,
      label: l10n.theme,
      child: SegmentedButton<ThemeMode>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          tapTargetSize: MaterialTapTargetSize.padded,
          minimumSize: WidgetStatePropertyAll(Size(48, 48)),
        ),
        segments: [
          ButtonSegment(
            value: ThemeMode.light,
            icon: const Icon(Icons.light_mode_outlined),
            label: Text(l10n.themeLight),
          ),
          ButtonSegment(
            value: ThemeMode.dark,
            icon: const Icon(Icons.dark_mode_outlined),
            label: Text(l10n.themeDark),
          ),
        ],
        selected: {current},
        onSelectionChanged: (s) =>
            context.read<SettingsCubit>().themeModeChanged(s.first),
      ),
    );
  }
}

/// Light/Dark popup menu for the medium (rail) layout.
class ThemeMenu extends StatelessWidget {
  const ThemeMenu({super.key = const Key('theme-menu')});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final current = _currentOption(context);
    return PopupMenuButton<ThemeMode>(
      tooltip: l10n.theme,
      icon: const Icon(Icons.brightness_6_outlined),
      onSelected: (m) => context.read<SettingsCubit>().themeModeChanged(m),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: ThemeMode.light,
          checked: current == ThemeMode.light,
          child: Text(l10n.themeLight),
        ),
        CheckedPopupMenuItem(
          value: ThemeMode.dark,
          checked: current == ThemeMode.dark,
          child: Text(l10n.themeDark),
        ),
      ],
    );
  }
}

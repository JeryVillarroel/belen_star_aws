import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/features/auth/presentation/auth_widgets.dart';
import 'package:belen_star/features/profile/bloc/profile_bloc.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/settings/presentation/language_switch.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Profile view and edit screen (Req 7.1 to 7.8). Shown inside the app shell.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _fullName = TextEditingController();
  final _phone = TextEditingController();
  final _country = TextEditingController();
  final _document = TextEditingController();

  @override
  void initState() {
    super.initState();
    final bloc = context.read<ProfileBloc>();
    _fill(bloc.state.profile);
    if (bloc.state.profile == null) bloc.add(const ProfileLoaded());
  }

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _country.dispose();
    _document.dispose();
    super.dispose();
  }

  void _fill(UserProfile? p) {
    if (p == null) return;
    _fullName.text = p.fullName;
    _phone.text = p.phone;
    _country.text = p.country;
    _document.text = p.document ?? '';
  }

  Map<String, dynamic> get _edited => <String, dynamic>{
        'fullName': _fullName.text,
        'phone': _phone.text,
        'country': _country.text,
        'document': _document.text,
      };

  Future<void> _save(UserProfile profile) async {
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<ProfileBloc>();
    final changes = changedProfileFields(profile, _edited);
    if (changesPhone(changes)) {
      // Req 7.4: warn before saving.
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.profilePhoneWarningTitle),
          content: Text(l10n.profilePhoneWarningBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              key: const Key('profile-phone-confirm'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.profilePhoneWarningConfirm),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    bloc.add(ProfileSaved(_edited));
  }

  void _onState(BuildContext context, ProfileState s) {
    final l10n = AppLocalizations.of(context)!;
    if (s.navigateToOnboarding) {
      context.go('/onboarding');
      return;
    }
    if (s.phoneTaken) _fill(s.profile); // Keep previous values (Req 7.6).
    if (s.saveCount > 0 && s.failure == null && s.fieldErrors.isEmpty) {
      _fill(s.profile);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.profileSaved)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocConsumer<ProfileBloc, ProfileState>(
      listenWhen: (a, b) =>
          a.saveCount != b.saveCount ||
          a.failure != b.failure ||
          a.navigateToOnboarding != b.navigateToOnboarding,
      listener: _onState,
      builder: (context, s) {
        final p = s.profile;
        return Scaffold(
          appBar: AppBar(title: Text(l10n.profileTitle)),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (s.status == ProfileStatus.loading ||
                      s.status == ProfileStatus.initial)
                    const LinearProgressIndicator(),
                  if (s.phoneTaken) AuthMessage(l10n.profileErrPhoneTaken),
                  if (s.failure != null && !s.phoneTaken)
                    AuthMessage(s.failure!.message),
                  if (p != null) ..._form(context, l10n, s, p),
                  const SizedBox(height: 24),
                  Text(l10n.profileAppearance,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Text(l10n.theme),
                  const SizedBox(height: 8),
                  const _ThemeSelector(),
                  const SizedBox(height: 16),
                  Text(l10n.language),
                  const SizedBox(height: 8),
                  const Align(
                      alignment: Alignment.centerLeft, child: LanguageSwitch()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _form(BuildContext context, AppLocalizations l10n,
      ProfileState s, UserProfile p) {
    final saving = s.status == ProfileStatus.saving;
    return [
      Row(children: [
        Icon(
          p.whatsappVerified ? Icons.verified : Icons.warning_amber_rounded,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(
          p.whatsappVerified
              ? l10n.profileWhatsappVerified
              : l10n.profileWhatsappNotVerified,
          key: const Key('profile-whatsapp-state'),
        ),
      ]),
      const SizedBox(height: 16),
      InputDecorator(
        key: const Key('profile-email'),
        decoration: InputDecoration(
          labelText: l10n.authEmail,
          helperText: l10n.profileEmailReadOnly,
        ),
        child: Text(p.email),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('profile-fullName'),
        controller: _fullName,
        decoration: InputDecoration(
          labelText: l10n.authFullName,
          errorText: authFieldError(l10n, s.fieldErrors, 'fullName'),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('profile-phone'),
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(
          labelText: l10n.authPhone,
          errorText: authFieldError(l10n, s.fieldErrors, 'phone'),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('profile-country'),
        controller: _country,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: l10n.authCountry,
          errorText: authFieldError(l10n, s.fieldErrors, 'country'),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('profile-document'),
        controller: _document,
        decoration: InputDecoration(
          labelText: l10n.authDocument,
          errorText: authFieldError(l10n, s.fieldErrors, 'document'),
        ),
      ),
      const SizedBox(height: 12),
      InputDecorator(
        decoration: InputDecoration(labelText: l10n.authProfile),
        child: Text(p.profile),
      ),
      const SizedBox(height: 16),
      FilledButton(
        key: const Key('profile-save'),
        onPressed: saving ? null : () => _save(p),
        child: Text(l10n.actionSave),
      ),
      if (saving)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(),
        ),
    ];
  }
}

/// Theme mode selector (Req 2.4, 7.8).
class _ThemeSelector extends StatelessWidget {
  const _ThemeSelector();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mode = context.select((SettingsCubit c) => c.state.themeMode);
    return SegmentedButton<ThemeMode>(
      key: const Key('profile-theme-selector'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: ThemeMode.light, label: Text(l10n.themeLight)),
        ButtonSegment(value: ThemeMode.dark, label: Text(l10n.themeDark)),
        ButtonSegment(value: ThemeMode.system, label: Text(l10n.themeSystem)),
      ],
      selected: {mode},
      onSelectionChanged: (s) =>
          context.read<SettingsCubit>().themeModeChanged(s.first),
    );
  }
}

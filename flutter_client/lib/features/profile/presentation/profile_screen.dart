import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/app_snack_bar.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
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
      showFeedbackSnackBar(ScaffoldMessenger.of(context), l10n.profileSaved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = Theme.of(context).extension<AppTokens>()!;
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
                padding: AppTokens.padding24,
                children: [
                  if (s.status == ProfileStatus.loading ||
                      s.status == ProfileStatus.initial)
                    const LinearProgressIndicator(),
                  if (s.phoneTaken) AuthMessage(l10n.profileErrPhoneTaken),
                  if (s.failure != null && !s.phoneTaken)
                    AuthMessage(s.failure!.message),
                  if (p != null) ..._form(context, l10n, s, p),
                  const SizedBox(height: kSectionSpacing),
                  BorderedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionHeader(title: l10n.profileAppearance),
                        const SizedBox(height: AppTokens.space12),
                        Text(l10n.theme, style: tokens.label),
                        const SizedBox(height: AppTokens.space8),
                        const _ThemeSelector(),
                        const SizedBox(height: AppTokens.space16),
                        Text(l10n.language, style: tokens.label),
                        const SizedBox(height: AppTokens.space8),
                        const Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: LanguageSwitch(),
                        ),
                      ],
                    ),
                  ),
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
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    const gap = SizedBox(height: AppTokens.space12);
    return [
      BorderedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: l10n.profileTitle),
            const SizedBox(height: AppTokens.space12),
            Row(children: [
              Icon(
                p.whatsappVerified
                    ? Icons.verified
                    : Icons.warning_amber_rounded,
                size: 20,
                color: p.whatsappVerified
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
              const SizedBox(width: AppTokens.space8),
              Expanded(
                child: Text(
                  p.whatsappVerified
                      ? l10n.profileWhatsappVerified
                      : l10n.profileWhatsappNotVerified,
                  key: const Key('profile-whatsapp-state'),
                  style: tokens.body,
                ),
              ),
            ]),
            const SizedBox(height: AppTokens.space16),
            InputDecorator(
              key: const Key('profile-email'),
              decoration: InputDecoration(
                labelText: l10n.authEmail,
                helperText: l10n.profileEmailReadOnly,
              ),
              child: Text(p.email, style: tokens.body),
            ),
            gap,
            AppFormField(
              key: const Key('profile-fullName'),
              controller: _fullName,
              label: l10n.authFullName,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(
                  authFieldError(l10n, s.fieldErrors, 'fullName')),
            ),
            gap,
            AppFormField(
              key: const Key('profile-phone'),
              controller: _phone,
              label: l10n.authPhone,
              keyboardType: TextInputType.phone,
              autovalidateMode: AutovalidateMode.always,
              validator:
                  authBlocError(authFieldError(l10n, s.fieldErrors, 'phone')),
            ),
            gap,
            AppFormField(
              key: const Key('profile-country'),
              controller: _country,
              label: l10n.authCountry,
              textCapitalization: TextCapitalization.characters,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(
                  authFieldError(l10n, s.fieldErrors, 'country')),
            ),
            gap,
            AppFormField(
              key: const Key('profile-document'),
              controller: _document,
              label: l10n.authDocument,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(
                  authFieldError(l10n, s.fieldErrors, 'document')),
            ),
            gap,
            InputDecorator(
              decoration: InputDecoration(labelText: l10n.authProfile),
              child: Text(p.profile, style: tokens.body),
            ),
            const SizedBox(height: AppTokens.space16),
            FilledButton(
              key: const Key('profile-save'),
              onPressed: saving ? null : () => _save(p),
              child: Text(l10n.actionSave),
            ),
            if (saving)
              const Padding(
                padding: EdgeInsetsDirectional.only(top: AppTokens.space12),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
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

import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/presentation/auth_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Registration form and email confirmation step (Req 5.1 to 5.5).
/// Controllers live in this State, so values are kept when Cognito rejects.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _country = TextEditingController();
  final _document = TextEditingController();
  final _password = TextEditingController();
  String? _profile;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _country, _document, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    context.read<AuthBloc>().add(RegisterSubmitted(
          fullName: _name.text,
          email: _email.text,
          phone: _phone.text.trim(),
          country: _country.text.trim().toUpperCase(),
          document: _document.text,
          profile: _profile ?? '',
          password: _password.text,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final u = state is Unauthenticated ? state : const Unauthenticated();
        if (u.step == AuthStep.confirmSignUp && u.email != null) {
          return AuthScaffold(
            title: l10n.authConfirmTitle,
            children: [ConfirmCodeForm(email: u.email!, state: u)],
          );
        }
        if (u.step == AuthStep.registered) {
          return AuthScaffold(
            title: l10n.authRegisterTitle,
            children: [
              AuthMessage(l10n.authRegisteredMessage, isError: false),
              FilledButton(
                key: const Key('register-to-login'),
                onPressed: () => context.go('/login'),
                child: Text(l10n.actionSignIn),
              ),
            ],
          );
        }
        String? err(String f) => authFieldError(l10n, u.fieldErrors, f);
        return AuthScaffold(
          title: l10n.authRegisterTitle,
          children: [
            AppFormField(
              key: const Key('reg-name'),
              controller: _name,
              label: l10n.authFullName,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('fullName')),
            ),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('reg-email'),
              controller: _email,
              label: l10n.authEmail,
              keyboardType: TextInputType.emailAddress,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('email')),
            ),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('reg-phone'),
              controller: _phone,
              label: l10n.authPhone,
              keyboardType: TextInputType.phone,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('phone')),
            ),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('reg-country'),
              controller: _country,
              label: l10n.authCountry,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('country')),
            ),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('reg-document'),
              controller: _document,
              label: l10n.authDocument,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('document')),
            ),
            const SizedBox(height: AppTokens.space12),
            DropdownButtonFormField<String>(
              key: const Key('reg-profile'),
              iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
              isExpanded: true,
              initialValue: _profile,
              decoration: InputDecoration(
                  labelText: l10n.authProfile, errorText: err('profile')),
              items: [
                DropdownMenuItem(
                    value: 'Denunciante',
                    child: Text(l10n.authProfileDenunciante)),
                DropdownMenuItem(
                    value: 'Reportador',
                    child: Text(l10n.authProfileReportador)),
              ],
              onChanged: (v) => setState(() => _profile = v),
            ),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('reg-password'),
              controller: _password,
              label: l10n.authPassword,
              obscureText: true,
              onFieldSubmitted: (_) => _submit(),
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('password')),
            ),
            const SizedBox(height: AppTokens.space16),
            if (u.message != null) AuthMessage(u.message!),
            AuthSubmitButton(
              key: const Key('reg-submit'),
              busy: u.busy,
              onPressed: _submit,
              label: l10n.actionSignUp,
            ),
            TextButton(
              onPressed: () => context.go('/login'),
              child: Text(l10n.authHaveAccount),
            ),
            const SizedBox(height: AppTokens.space8),
            const AuthLegalLinks(),
          ],
        );
      },
    );
  }
}
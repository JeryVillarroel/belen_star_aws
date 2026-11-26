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
            if (u.message != null) AuthMessage(u.message!),
            TextField(
              key: const Key('reg-name'),
              controller: _name,
              decoration: InputDecoration(
                  labelText: l10n.authFullName, errorText: err('fullName')),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('reg-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                  labelText: l10n.authEmail, errorText: err('email')),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('reg-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  labelText: l10n.authPhone, errorText: err('phone')),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('reg-country'),
              controller: _country,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                  labelText: l10n.authCountry, errorText: err('country')),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('reg-document'),
              controller: _document,
              decoration: InputDecoration(
                  labelText: l10n.authDocument, errorText: err('document')),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('reg-profile'),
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
            const SizedBox(height: 12),
            TextField(
              key: const Key('reg-password'),
              controller: _password,
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                  labelText: l10n.authPassword, errorText: err('password')),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('reg-submit'),
              onPressed: u.busy ? null : _submit,
              child: Text(l10n.actionSignUp),
            ),
            TextButton(
              onPressed: () => context.go('/login'),
              child: Text(l10n.authHaveAccount),
            ),
            const SizedBox(height: 8),
            const AuthLegalLinks(),
          ],
        );
      },
    );
  }
}

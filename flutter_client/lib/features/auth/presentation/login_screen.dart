import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/presentation/auth_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Login form (Req 5.6 to 5.8). Shows [AppLogo] and the App_Name.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.returnTo});

  /// In-app path to open after sign-in.
  final String? returnTo;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() => context
      .read<AuthBloc>()
      .add(LoginSubmitted(email: _email.text, password: _password.text));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocConsumer<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is Authenticated) context.go(widget.returnTo ?? '/home');
      },
      builder: (context, state) {
        final u = state is Unauthenticated ? state : const Unauthenticated();
        if (u.step == AuthStep.confirmSignUp && u.email != null) {
          return AuthScaffold(
            title: l10n.authConfirmTitle,
            children: [ConfirmCodeForm(email: u.email!, state: u)],
          );
        }
        return AuthScaffold(
          title: l10n.authLoginTitle,
          children: [
            if (u.step == AuthStep.registered)
              AuthMessage(l10n.authRegisteredMessage, isError: false),
            if (u.step == AuthStep.passwordReset)
              AuthMessage(l10n.authPasswordResetMessage, isError: false),
            if (u.message != null) AuthMessage(u.message!),
            TextField(
              key: const Key('login-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: l10n.authEmail,
                errorText: authFieldError(l10n, u.fieldErrors, 'email'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('login-password'),
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.authPassword,
                errorText: authFieldError(l10n, u.fieldErrors, 'password'),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('login-submit'),
              onPressed: u.busy ? null : _submit,
              child: Text(l10n.actionSignIn),
            ),
            TextButton(
              onPressed: () => context.go('/forgot-password'),
              child: Text(l10n.authForgotLink),
            ),
            TextButton(
              onPressed: () => context.go('/register'),
              child: Text(l10n.authNoAccount),
            ),
            const SizedBox(height: 8),
            const AuthLegalLinks(),
          ],
        );
      },
    );
  }
}

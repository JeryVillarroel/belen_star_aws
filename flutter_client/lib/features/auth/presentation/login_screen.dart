import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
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
            AppFormField(
              key: const Key('login-email'),
              controller: _email,
              label: l10n.authEmail,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(
                  authFieldError(l10n, u.fieldErrors, 'email')),
            ),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('login-password'),
              controller: _password,
              label: l10n.authPassword,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(
                  authFieldError(l10n, u.fieldErrors, 'password')),
            ),
            const SizedBox(height: AppTokens.space16),
            if (u.message != null) AuthMessage(u.message!),
            AuthSubmitButton(
              key: const Key('login-submit'),
              busy: u.busy,
              onPressed: _submit,
              label: l10n.actionSignIn,
            ),            TextButton(
              onPressed: () => context.go('/forgot-password'),
              child: Text(l10n.authForgotLink),
            ),
            TextButton(
              onPressed: () => context.go('/register'),
              child: Text(l10n.authNoAccount),
            ),
            const SizedBox(height: AppTokens.space8),
            const AuthLegalLinks(),
          ],
        );
      },
    );
  }
}

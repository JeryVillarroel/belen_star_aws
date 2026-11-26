import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/presentation/auth_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Forgot-password flow: request a code, then set a new password (Req 5.9).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final u = state is Unauthenticated ? state : const Unauthenticated();
        String? err(String f) => authFieldError(l10n, u.fieldErrors, f);
        if (u.step == AuthStep.passwordReset) {
          return AuthScaffold(
            title: l10n.authForgotTitle,
            children: [
              AuthMessage(l10n.authPasswordResetMessage, isError: false),
              FilledButton(
                onPressed: () => context.go('/login'),
                child: Text(l10n.actionSignIn),
              ),
            ],
          );
        }
        if (u.step == AuthStep.resetCodeSent && u.email != null) {
          return AuthScaffold(
            title: l10n.authForgotTitle,
            children: [
              Text(l10n.authResetCodeSentHint),
              const SizedBox(height: 12),
              if (u.message != null) AuthMessage(u.message!),
              TextField(
                key: const Key('reset-code'),
                controller: _code,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: l10n.authCode, errorText: err('code')),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('reset-password'),
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(
                    labelText: l10n.authNewPassword,
                    errorText: err('password')),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('reset-submit'),
                onPressed: u.busy
                    ? null
                    : () => context.read<AuthBloc>().add(
                        ForgotPasswordConfirmed(
                            email: u.email!,
                            code: _code.text,
                            newPassword: _password.text)),
                child: Text(l10n.actionConfirm),
              ),
            ],
          );
        }
        return AuthScaffold(
          title: l10n.authForgotTitle,
          children: [
            Text(l10n.authResetHint),
            const SizedBox(height: 12),
            if (u.message != null) AuthMessage(u.message!),
            TextField(
              key: const Key('forgot-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                  labelText: l10n.authEmail, errorText: err('email')),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('forgot-submit'),
              onPressed: u.busy
                  ? null
                  : () => context
                      .read<AuthBloc>()
                      .add(ForgotPasswordRequested(_email.text)),
              child: Text(l10n.authSendCode),
            ),
            TextButton(
              onPressed: () => context.go('/login'),
              child: Text(l10n.authBackToLogin),
            ),
          ],
        );
      },
    );
  }
}

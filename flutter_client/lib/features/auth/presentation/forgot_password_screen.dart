import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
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
              const SizedBox(height: AppTokens.space12),
              AppFormField(
                key: const Key('reset-code'),
                controller: _code,
                label: l10n.authCode,
                keyboardType: TextInputType.number,
                autovalidateMode: AutovalidateMode.always,
                validator: authBlocError(err('code')),
              ),
              const SizedBox(height: AppTokens.space12),
              AppFormField(
                key: const Key('reset-password'),
                controller: _password,
                label: l10n.authNewPassword,
                obscureText: true,
                autovalidateMode: AutovalidateMode.always,
                validator: authBlocError(err('password')),
              ),
              const SizedBox(height: AppTokens.space16),
              if (u.message != null) AuthMessage(u.message!),
              AuthSubmitButton(
                key: const Key('reset-submit'),
                busy: u.busy,
                onPressed: () => context.read<AuthBloc>().add(
                    ForgotPasswordConfirmed(
                        email: u.email!,
                        code: _code.text,
                        newPassword: _password.text)),
                label: l10n.actionConfirm,
              ),
            ],
          );
        }
        return AuthScaffold(
          title: l10n.authForgotTitle,
          children: [
            Text(l10n.authResetHint),
            const SizedBox(height: AppTokens.space12),
            AppFormField(
              key: const Key('forgot-email'),
              controller: _email,
              label: l10n.authEmail,
              keyboardType: TextInputType.emailAddress,
              autovalidateMode: AutovalidateMode.always,
              validator: authBlocError(err('email')),
            ),
            const SizedBox(height: AppTokens.space16),
            if (u.message != null) AuthMessage(u.message!),
            AuthSubmitButton(
              key: const Key('forgot-submit'),
              busy: u.busy,
              onPressed: () => context
                  .read<AuthBloc>()
                  .add(ForgotPasswordRequested(_email.text)),
              label: l10n.authSendCode,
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
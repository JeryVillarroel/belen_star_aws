import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Localized message of a validator error code.
String? authFieldError(AppLocalizations l10n, Map<String, String> errors,
    String field) {
  final code = errors[field];
  if (code == null) return null;
  return switch (code) {
    ValidationCode.required => l10n.authErrRequired,
    ValidationCode.tooLong => l10n.authErrTooLong,
    _ => l10n.authErrInvalid,
  };
}

/// Centered, width-limited card with the logo and App_Name on top
/// (Req 21.9, 21.10).
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AppLogo(height: 56)),
                  const SizedBox(height: 24),
                  Text(title,
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthMessage extends StatelessWidget {
  const AuthMessage(this.text, {super.key, this.isError = true});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(text,
            key: const Key('auth-message'),
            style: TextStyle(color: isError ? scheme.error : scheme.primary)),
      ),
    );
  }
}

/// Email confirmation code entry used after sign-up (Req 5.4).
class ConfirmCodeForm extends StatefulWidget {
  const ConfirmCodeForm({super.key, required this.email, required this.state});

  final String email;
  final Unauthenticated state;

  @override
  State<ConfirmCodeForm> createState() => _ConfirmCodeFormState();
}

class _ConfirmCodeFormState extends State<ConfirmCodeForm> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final s = widget.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.authConfirmHint),
        const SizedBox(height: 12),
        if (s.message != null) AuthMessage(s.message!),
        TextField(
          key: const Key('confirm-code'),
          controller: _code,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.authCode,
            errorText: authFieldError(l10n, s.fieldErrors, 'code'),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('confirm-submit'),
          onPressed: s.busy
              ? null
              : () => context.read<AuthBloc>().add(
                  ConfirmCodeSubmitted(email: widget.email, code: _code.text)),
          child: Text(l10n.actionConfirm),
        ),
        TextButton(
          onPressed: s.busy
              ? null
              : () => context
                  .read<AuthBloc>()
                  .add(ResendConfirmationRequested(widget.email)),
          child: Text(l10n.authResendCode),
        ),
      ],
    );
  }
}

/// Intro text and links to the Privacy and Terms pages (Req 2.7).
class AuthLegalLinks extends StatelessWidget {
  const AuthLegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text(l10n.infoAuthLegalIntro,
            style: Theme.of(context).textTheme.bodySmall),
        TextButton(
          key: const Key('auth-privacy-link'),
          onPressed: () => context.go(const AppRoute.infoPrivacy().location),
          child: Text(l10n.infoAuthPrivacyLink),
        ),
        TextButton(
          key: const Key('auth-terms-link'),
          onPressed: () => context.go(const AppRoute.infoTerms().location),
          child: Text(l10n.infoAuthTermsLink),
        ),
      ],
    );
  }
}
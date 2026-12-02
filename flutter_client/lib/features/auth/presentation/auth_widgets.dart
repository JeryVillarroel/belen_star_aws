import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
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

/// Validator that shows an error already computed by the bloc.
///
/// Used with [AutovalidateMode.always] so [AppFormField] renders the
/// bloc's field error below the input without validating locally.
FormFieldValidator<String> authBlocError(String? error) => (_) => error;

/// Centered, width-limited card with the logo and App_Name on top
/// (Req 21.9, 21.10). The form sits inside a [BorderedCard] (max 440 px).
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
            padding: AppTokens.padding24,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AppLogo(height: 56)),
                  const SizedBox(height: AppTokens.space24),
                  PageHeader(title: title, maxWidth: double.infinity),
                  BorderedCard(
                    padding: AppTokens.padding24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = theme.extension<AppTokens>()!;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppTokens.space12),
      child: Semantics(
        liveRegion: true,
        child: Text(text,
            key: const Key('auth-message'),
            style: tokens.body
                .copyWith(color: isError ? scheme.error : scheme.primary)),
      ),
    );
  }
}

/// Primary action of an auth form. Disabled while [busy], with a progress
/// indicator inside the button.
class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: AppTokens.space8),
          ],
          Flexible(child: Text(label)),
        ],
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
        AppFormField(
          key: const Key('confirm-code'),
          controller: _code,
          label: l10n.authCode,
          keyboardType: TextInputType.number,
          autovalidateMode: AutovalidateMode.always,
          validator: authBlocError(authFieldError(l10n, s.fieldErrors, 'code')),
        ),
        const SizedBox(height: AppTokens.space16),
        AuthSubmitButton(
          key: const Key('confirm-submit'),
          busy: s.busy,
          onPressed: () => context.read<AuthBloc>().add(
              ConfirmCodeSubmitted(email: widget.email, code: _code.text)),
          label: l10n.actionConfirm,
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
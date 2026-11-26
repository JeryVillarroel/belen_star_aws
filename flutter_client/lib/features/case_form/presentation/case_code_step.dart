import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/case_form/bloc/case_form_bloc.dart';
import 'package:belen_star/features/case_form/bloc/case_verification_bloc.dart';
import 'package:belen_star/features/onboarding/presentation/onboarding_messages.dart'
    show formatCountdown;
import 'package:belen_star/l10n/app_localizations.dart';

/// Localized message for a verification failure; same texts as the WhatsApp
/// onboarding (Req 10.5 and Req 6.7 to 6.11).
String? caseCodeFailureMessage(
    AppLocalizations l10n, CaseVerificationState state) {
  final f = state.failure;
  if (f == null) return null;
  return switch (f) {
    CodeIncorrectFailure(:final remainingAttempts) =>
      (remainingAttempts ?? state.remainingAttempts) != null
          ? l10n.onboardingErrIncorrect(
              (remainingAttempts ?? state.remainingAttempts)!)
          : l10n.onboardingErrIncorrectUnknown,
    CodeExpiredFailure() => l10n.onboardingErrExpired,
    CodeNotFoundFailure() => l10n.onboardingErrNotFound,
    CodeAttemptsExceededFailure() => l10n.onboardingErrAttempts,
    RateLimitedFailure(:final code, :final retryAfterSeconds) =>
      retryAfterSeconds == null
          ? l10n.onboardingErrWaitUnknown
          : code == 'CODE_REQUEST_LIMIT_EXCEEDED'
              ? l10n.onboardingErrRequestLimit(retryAfterSeconds)
              : l10n.onboardingErrResendTooSoon(retryAfterSeconds),
    WhatsappNumberInvalidFailure() => l10n.onboardingErrInvalidNumber,
    _ => f.message,
  };
}

/// Message for the reason the user is back at the code step (Req 10.13, 10.15).
String? caseFormNoticeMessage(AppLocalizations l10n, CaseFormNotice n) =>
    switch (n) {
      CaseFormNotice.none => null,
      CaseFormNotice.tokenExpired => l10n.caseFormTokenExpired,
      CaseFormNotice.tokenRejected => l10n.caseFormTokenRejected,
    };

/// Code request and confirmation step (Req 10.3 to 10.5).
class CaseCodeStep extends StatefulWidget {
  const CaseCodeStep({super.key, this.notice = CaseFormNotice.none});

  final CaseFormNotice notice;

  @override
  State<CaseCodeStep> createState() => _CaseCodeStepState();
}

class _CaseCodeStepState extends State<CaseCodeStep> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() =>
      context.read<CaseVerificationBloc>().add(CaseCodeSubmitted(_code.text));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return BlocBuilder<CaseVerificationBloc, CaseVerificationState>(
      builder: (context, s) {
        final message = caseCodeFailureMessage(l10n, s);
        final notice = caseFormNoticeMessage(l10n, widget.notice);
        final expiresIn = s.expiresInSeconds;
        final resendIn = s.resendInSeconds;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.caseFormCodeTitle,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l10n.caseFormCodeIntro),
            const SizedBox(height: 12),
            if (notice != null)
              _Banner(
                  key: const Key('case-code-notice'),
                  text: notice,
                  color: scheme.tertiaryContainer),
            if (message != null)
              _Banner(
                  key: const Key('case-code-error'),
                  text: message,
                  color: scheme.errorContainer),
            if (s.codeIssued) ...[
              if (expiresIn != null && expiresIn > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l10n.onboardingExpiresIn(formatCountdown(expiresIn)),
                    key: const Key('case-code-expires'),
                  ),
                ),
              if (expiresIn == 0 && s.failure == null)
                _Banner(text: l10n.onboardingCodeExpired, color: scheme.errorContainer),
              TextField(
                key: const Key('case-code-input'),
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l10n.onboardingCodeLabel,
                  errorText: s.codeInvalid ? l10n.onboardingCodeFieldError : null,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('case-code-submit'),
                onPressed: s.busy ? null : _submit,
                child: Text(l10n.onboardingSubmit),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              key: const Key('case-code-request'),
              onPressed: s.canRequestCode
                  ? () => context
                      .read<CaseVerificationBloc>()
                      .add(const CaseCodeRequested())
                  : null,
              child: Text(s.codeIssued
                  ? l10n.onboardingResendCode
                  : l10n.onboardingRequestCode),
            ),
            if (resendIn > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l10n.onboardingResendIn(resendIn),
                    key: const Key('case-code-resend-in')),
              ),
            if (s.busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: 16),
            Text(l10n.onboardingNote24h,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        );
      },
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(text),
        ),
      );
}

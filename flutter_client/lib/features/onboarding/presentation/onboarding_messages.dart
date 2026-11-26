import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/onboarding/bloc/onboarding_bloc.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Formats [seconds] as `m:ss`.
String formatCountdown(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Localized message for the failure held in [state], or null (Req 6.7 to 6.11).
/// The sandbox instructions of `WHATSAPP_NUMBER_INVALID` are a separate line,
/// see [onboardingFailureHelp].
String? onboardingFailureMessage(
    AppLocalizations l10n, OnboardingState state) {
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
    PhoneAlreadyVerifiedFailure() => l10n.onboardingErrPhoneTaken,
    _ => f.message,
  };
}

/// Extra instructions shown under the message (Req 6.10).
String? onboardingFailureHelp(AppLocalizations l10n, OnboardingState state) =>
    state.failure is WhatsappNumberInvalidFailure
        ? l10n.onboardingSandboxHelp
        : null;

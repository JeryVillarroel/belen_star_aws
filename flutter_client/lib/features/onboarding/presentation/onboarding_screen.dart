import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/features/auth/presentation/auth_widgets.dart';
import 'package:belen_star/features/onboarding/bloc/onboarding_bloc.dart';
import 'package:belen_star/features/onboarding/presentation/onboarding_messages.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// WhatsApp verification screen (Req 6.3 to 6.14).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.homePath = '/home'});

  /// Path opened after a successful or already-done verification.
  final String homePath;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    final bloc = context.read<OnboardingBloc>();
    if (bloc.state.profile == null) bloc.add(const ProfileRequested());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() =>
      context.read<OnboardingBloc>().add(CodeSubmitted(_code.text));

  Future<void> _onState(BuildContext context, OnboardingState s) async {
    if (s.status == OnboardingStatus.alreadyVerified) {
      context.go(widget.homePath);
    } else if (s.status == OnboardingStatus.verified) {
      // Let the success animation play before leaving (Req 6.13).
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (context.mounted) context.go(widget.homePath);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocConsumer<OnboardingBloc, OnboardingState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: _onState,
      builder: (context, s) {
        if (s.status == OnboardingStatus.verified) {
          return _OnboardingCardLayout(
            title: l10n.onboardingTitle,
            children: [_SuccessBadge(label: l10n.onboardingSuccess)],
          );
        }
        final message = onboardingFailureMessage(l10n, s);
        final help = onboardingFailureHelp(l10n, s);
        final resendIn = s.resendInSeconds;
        final expiresIn = s.expiresInSeconds;
        return _OnboardingCardLayout(
          title: l10n.onboardingTitle,
          children: [
            if (s.profile != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(l10n.onboardingIntro(s.profile!.phone)),
              ),
            if (message != null) AuthMessage(message),
            if (help != null) AuthMessage(help),
            if (s.failure is PhoneAlreadyVerifiedFailure)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const Key('onboarding-change-phone'),
                  onPressed: () => context.go('/profile'),
                  child: Text(l10n.onboardingChangePhone),
                ),
              ),
            if (s.codeIssued) ...[
              if (expiresIn != null && expiresIn > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l10n.onboardingExpiresIn(formatCountdown(expiresIn)),
                    key: const Key('onboarding-expires'),
                  ),
                ),
              if (expiresIn == 0 && s.failure == null)
                AuthMessage(l10n.onboardingCodeExpired),
              AppFormField(
                key: const Key('onboarding-code'),
                controller: _code,
                label: l10n.onboardingCodeLabel,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autovalidateMode: AutovalidateMode.always,
                validator: (_) =>
                    s.codeInvalid ? l10n.onboardingCodeFieldError : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('onboarding-submit'),
                onPressed: s.busy ? null : _submit,
                child: Text(l10n.onboardingSubmit),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              key: const Key('onboarding-request'),
              onPressed: s.canRequestCode
                  ? () => context
                      .read<OnboardingBloc>()
                      .add(const CodeRequested())
                  : null,
              child: Text(s.codeIssued
                  ? l10n.onboardingResendCode
                  : l10n.onboardingRequestCode),
            ),
            if (resendIn > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l10n.onboardingResendIn(resendIn),
                    key: const Key('onboarding-resend-in')),
              ),
            if (s.busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: 16),
            Text(
              l10n.onboardingNote24h,
              key: const Key('onboarding-note'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }
}

/// Centered, width-limited layout: logo above a [BorderedCard] holding the
/// [PageHeader] and the screen content.
class _OnboardingCardLayout extends StatelessWidget {
  const _OnboardingCardLayout({required this.title, required this.children});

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
                  BorderedCard(
                    padding: AppTokens.padding24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PageHeader(title: title),
                        ...children,
                      ],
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

class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      liveRegion: true,
      label: label,
      child: TweenAnimationBuilder<double>(
        key: const Key('onboarding-success'),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.elasticOut,
        builder: (context, v, child) => Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.scale(scale: v, child: child),
        ),
        child: Column(
          children: [
            Icon(Icons.check_circle, size: 96, color: color),
            const SizedBox(height: 12),
            Text(label, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}

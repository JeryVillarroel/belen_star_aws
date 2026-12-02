import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/bloc/inactivity_controller.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Wraps the app. While authenticated, 30 minutes without pointer or keyboard
/// input shows a "still there?" dialog; without confirmation within 2 minutes
/// it dispatches [SignedOut] (Req 17.6, 18.7).
class InactivityGuard extends StatefulWidget {
  const InactivityGuard({
    super.key,
    required this.child,
    this.idleTimeout = const Duration(minutes: 30),
    this.confirmTimeout = const Duration(minutes: 2),
  });

  final Widget child;
  final Duration idleTimeout;
  final Duration confirmTimeout;

  @override
  State<InactivityGuard> createState() => _InactivityGuardState();
}

class _InactivityGuardState extends State<InactivityGuard> {
  late final InactivityController _controller;

  @override
  void initState() {
    super.initState();
    _controller = InactivityController(
      idleTimeout: widget.idleTimeout,
      confirmTimeout: widget.confirmTimeout,
      onTimeout: () {
        if (mounted) context.read<AuthBloc>().add(const SignedOut());
      },
    );
    HardwareKeyboard.instance.addHandler(_onKey);
    if (context.read<AuthBloc>().state is Authenticated) _controller.start();
  }

  bool _onKey(KeyEvent event) {
    _controller.registerActivity();
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is Authenticated) {
          if (_controller.phase == InactivityPhase.idle) _controller.start();
        } else {
          _controller.stop();
        }
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _controller.registerActivity(),
        onPointerMove: (_) => _controller.registerActivity(),
        onPointerHover: (_) => _controller.registerActivity(),
        onPointerSignal: (_) => _controller.registerActivity(),
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, child) {
            final warning = _controller.phase == InactivityPhase.warning;
            return Stack(
              children: [
                child!,
                if (warning) ...[
                  ModalBarrier(
                    dismissible: false,
                    color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.54),
                  ),
                  _ConfirmDialog(onConfirm: _controller.confirm),
                ],
              ],
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({required this.onConfirm});

  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: AlertDialog(
        title: Text(l10n.inactivityTitle),
        content: Text(l10n.inactivityBody),
        actions: [
          FilledButton(
            onPressed: onConfirm,
            child: Text(l10n.inactivityConfirm),
          ),
        ],
      ),
    );
  }
}

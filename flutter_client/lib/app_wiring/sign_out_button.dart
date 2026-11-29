import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Sign-out control shown in the shell header for signed-in users. Dispatches
/// [SignedOut] and goes to the Portal.
///
/// [foregroundColor] is applied to label and icon. With [iconOnly] only the
/// icon is shown, with the label as tooltip (for the narrowest widths).
class SignOutButton extends StatelessWidget {
  const SignOutButton({super.key, this.foregroundColor, this.iconOnly = false});

  final Color? foregroundColor;
  final bool iconOnly;

  void _signOut(BuildContext context) {
    context.read<AuthBloc>().add(const SignedOut());
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (iconOnly) {
      return IconButton(
        key: const Key('sign-out'),
        tooltip: l10n.actionSignOut,
        icon: const Icon(Icons.logout),
        color: foregroundColor,
        onPressed: () => _signOut(context),
      );
    }
    return TextButton.icon(
      key: const Key('sign-out'),
      style: foregroundColor == null
          ? null
          : TextButton.styleFrom(foregroundColor: foregroundColor),
      icon: const Icon(Icons.logout),
      label: Text(l10n.actionSignOut),
      onPressed: () => _signOut(context),
    );
  }
}

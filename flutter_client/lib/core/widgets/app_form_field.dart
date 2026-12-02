import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/breakpoints.dart';
import '../theme/app_tokens.dart';

/// [TextFormField] with a label, the error text below the input and the
/// error announced through a live-region [Semantics].
///
/// Validators, controllers and callbacks are the caller's; nothing is
/// validated here. The field is at least 44 px high in compact width and
/// 40 px otherwise.
class AppFormField extends StatelessWidget {
  const AppFormField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.validator,
    this.onChanged,
    this.onSaved,
    this.onFieldSubmitted,
    this.helperText,
    this.hintText,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.autovalidateMode,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.autofillHints,
    this.prefixIcon,
    this.suffixIcon,
  });

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final FormFieldSetter<String>? onSaved;
  final ValueChanged<String>? onFieldSubmitted;
  final String? helperText;
  final String? hintText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final AutovalidateMode? autovalidateMode;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final Iterable<String>? autofillHints;
  final Widget? prefixIcon;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    final compact =
        Breakpoint.of(MediaQuery.sizeOf(context).width) == Breakpoint.compact;
    final minHeight = compact ? 44.0 : 40.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: TextFormField(
            controller: controller,
            initialValue: controller == null ? initialValue : null,
            focusNode: focusNode,
            validator: validator,
            onChanged: onChanged,
            onSaved: onSaved,
            onFieldSubmitted: onFieldSubmitted,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            textCapitalization: textCapitalization,
            inputFormatters: inputFormatters,
            autovalidateMode: autovalidateMode,
            autofillHints: autofillHints,
            obscureText: obscureText,
            enabled: enabled,
            readOnly: readOnly,
            maxLines: obscureText ? 1 : maxLines,
            minLines: minLines,
            maxLength: maxLength,
            style: tokens.body,
            decoration: InputDecoration(
              labelText: label,
              hintText: hintText,
              helperText: helperText,
              prefixIcon: prefixIcon,
              suffixIcon: suffixIcon,
              errorMaxLines: 3,
            ),
            errorBuilder: (context, error) => Semantics(
              liveRegion: true,
              container: true,
              child: Text(
                error,
                style: tokens.caption.copyWith(color: theme.colorScheme.error),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

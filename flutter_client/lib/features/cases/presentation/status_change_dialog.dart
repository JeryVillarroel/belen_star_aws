import 'package:flutter/material.dart';

import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/util/query_builders.dart';
import 'package:belen_star/core/validation/case_form_validator.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Result of the status dialog.
typedef StatusChoice = ({String status, String note});

/// Statuses that need a confirmation before they are sent (Req 11.10).
bool statusNeedsConfirmation(String status) =>
    status == 'ENCONTRADO' || status == 'CERRADO';

/// Shows the status-change dialog. Returns the chosen status and note, or null
/// when cancelled. Confirmation for ENCONTRADO and CERRADO is part of the flow.
Future<StatusChoice?> showStatusChangeDialog(
  BuildContext context, {
  required String currentStatus,
}) {
  return showDialog<StatusChoice>(
    context: context,
    builder: (_) => StatusChangeDialog(currentStatus: currentStatus),
  );
}

class StatusChangeDialog extends StatefulWidget {
  const StatusChangeDialog({super.key, required this.currentStatus});

  final String currentStatus;

  @override
  State<StatusChangeDialog> createState() => _StatusChangeDialogState();
}

class _StatusChangeDialogState extends State<StatusChangeDialog> {
  final _note = TextEditingController();
  late String _selected = widget.currentStatus;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final navigator = Navigator.of(context);
    if (statusNeedsConfirmation(_selected)) {
      final l10n = AppLocalizations.of(context)!;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.casesStatusConfirmTitle),
          content: Text(l10n.casesStatusConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              key: const Key('status-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.actionConfirm),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    navigator.pop((status: _selected, note: _note.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final noteError = validateStatusNote(_note.text);
    final enabled = canSubmitStatusChange(
      currentStatus: widget.currentStatus,
      selectedStatus: _selected,
      note: _note.text,
    );
    return EnsureAppTokens(
      child: AlertDialog(
        title: Text(l10n.casesStatusDialogTitle),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('status-select'),
                  iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  initialValue: _selected,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.casesStatusNew),
                  items: [
                    for (final s in caseStatusValues)
                      DropdownMenuItem(
                        value: s,
                        child: Text(caseStatusLabel(l10n, s)),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selected = v ?? _selected),
                ),
                if (_selected == widget.currentStatus)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: AppTokens.space8,
                      ),
                      child: Builder(
                        builder: (ctx) => Text(
                          l10n.casesStatusSame,
                          style: Theme.of(ctx).extension<AppTokens>()!.caption,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: AppTokens.space12),
                TextField(
                  key: const Key('status-note'),
                  controller: _note,
                  minLines: 2,
                  maxLines: 5,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.casesStatusNote,
                    counterText: '${_note.text.length}/$maxStatusNoteLength',
                    errorText: noteError == null
                        ? null
                        : validationMessage(l10n, noteError),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            key: const Key('status-submit'),
            onPressed: enabled ? _submit : null,
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    );
  }
}

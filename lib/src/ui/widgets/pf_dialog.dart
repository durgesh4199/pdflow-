import 'package:flutter/material.dart';

import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import 'pf_button.dart';

/// The spec's dialog: radius `lg`, raised fill, `lg` elevation, title, one line
/// of consequence, then right-aligned ghost Cancel plus the confirm button.
///
/// A destructive confirm is an *outlined error* button, not a filled red one —
/// the no-flood rule holds for the error token too.
class PfDialog extends StatelessWidget {
  const PfDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  /// Shows the dialog and resolves true only if the confirm button was tapped.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x8c161826),
      builder: (context) => PfDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) => PfDialogSurface(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: PdflowType.title),
        const SizedBox(height: Nocturne.space3),
        Text(
          message,
          style: PdflowType.body.copyWith(
            fontSize: 13,
            color: const Color(0xd9e9e9ed), // 85%
          ),
        ),
        const SizedBox(height: Nocturne.space4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            PfButton.ghost(
              label: cancelLabel,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(width: Nocturne.space3),
            PfButton(
              label: confirmLabel,
              variant: destructive
                  ? PfButtonVariant.destructive
                  : PfButtonVariant.primary,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ],
    ),
  );
}

/// The shared dialog shell: radius `lg`, raised fill, `lg` elevation.
///
/// The fill comes from a [Material] rather than a plain container, because
/// `showDialog` does not insert one and any ink-based child — a `TextField`, an
/// `InkWell` — asserts without a Material ancestor. The shadow stays on the
/// outer box so it is not clipped.
class PfDialogSurface extends StatelessWidget {
  const PfDialogSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Nocturne.space8),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: const BoxDecoration(
          borderRadius: Nocturne.borderLg,
          boxShadow: Nocturne.shadowLg,
        ),
        child: Material(
          color: Nocturne.surfaceRaised,
          borderRadius: Nocturne.borderLg,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(Nocturne.space6),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// Prompts for a single line of text — used for renaming a document.
class PfPromptDialog extends StatefulWidget {
  const PfPromptDialog({
    super.key,
    required this.title,
    required this.initialValue,
    this.confirmLabel = 'Save',
  });

  final String title;
  final String initialValue;
  final String confirmLabel;

  /// Resolves to the new value, or null if cancelled or left blank.
  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String initialValue,
    String confirmLabel = 'Save',
  }) => showDialog<String>(
    context: context,
    barrierColor: const Color(0x8c161826),
    builder: (context) => PfPromptDialog(
      title: title,
      initialValue: initialValue,
      confirmLabel: confirmLabel,
    ),
  );

  @override
  State<PfPromptDialog> createState() => _PfPromptDialogState();
}

class _PfPromptDialogState extends State<PfPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  )..selection = TextSelection(
    baseOffset: 0,
    extentOffset: widget.initialValue.length,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    Navigator.of(context).pop(value.isEmpty ? null : value);
  }

  @override
  Widget build(BuildContext context) => PfDialogSurface(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: PdflowType.title),
        const SizedBox(height: Nocturne.space4),
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            // An input recedes rather than rises: the ground colour inside a
            // raised dialog, with the same hairline a card gets.
            color: Nocturne.bg,
            borderRadius: Nocturne.borderMd,
            border: Border.all(color: Nocturne.divider),
          ),
          child: Center(
            child: TextField(
              controller: _controller,
              autofocus: true,
              onSubmitted: (_) => _submit(),
              cursorColor: Nocturne.accent,
              cursorWidth: 1.5,
              style: PdflowType.body.copyWith(fontSize: 14),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
        const SizedBox(height: Nocturne.space4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            PfButton.ghost(
              label: 'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: Nocturne.space3),
            PfButton(label: widget.confirmLabel, onPressed: _submit),
          ],
        ),
      ],
    ),
  );
}

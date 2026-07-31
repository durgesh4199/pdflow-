import 'package:flutter/material.dart';

import '../../core/exceptions.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';

/// Shows the spec's snackbar: neutral-tag fill, radius `md`, `md` elevation,
/// message on the left and an accent action on the right.
///
/// Built by hand rather than through `SnackBarThemeData` alone because the spec
/// puts the hairline ring in the shadow list, which `SnackBar` cannot express.
void showPfSnackBar(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
  bool isError = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(Nocturne.space6),
        content: _PfSnackBarBody(
          message: message,
          actionLabel: actionLabel,
          isError: isError,
          onAction: onAction == null
              ? null
              : () {
                  messenger.hideCurrentSnackBar();
                  onAction();
                },
        ),
      ),
    );
}

/// Reports a caught error.
///
/// Every failure the app raises deliberately is a [PdfEditorException] carrying
/// a message written for the user; anything else gets a generic line rather than
/// leaking a stack trace into the UI.
void showPfError(BuildContext context, Object error) {
  final message = error is PdfEditorException
      ? error.message
      : 'Something went wrong.';
  showPfSnackBar(context, message, isError: true);
}

class _PfSnackBarBody extends StatelessWidget {
  const _PfSnackBarBody({
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.isError,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Nocturne.space6, vertical: 12),
    decoration: BoxDecoration(
      color: Nocturne.neutralTagBg,
      borderRadius: Nocturne.borderMd,
      boxShadow: Nocturne.shadowMd,
    ),
    child: Row(
      children: [
        if (isError) ...[
          const Icon(
            Icons.error_outline,
            size: 16,
            color: Nocturne.error,
          ),
          const SizedBox(width: Nocturne.space3),
        ],
        Expanded(
          child: Text(
            message,
            style: PdflowType.body.copyWith(
              fontSize: 13,
              color: const Color(0xfff3f5fe),
            ),
          ),
        ),
        if (actionLabel != null) ...[
          const SizedBox(width: Nocturne.space6),
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Text(
              actionLabel!,
              style: PdflowType.label.copyWith(color: Nocturne.accent),
            ),
          ),
        ],
      ],
    ),
  );
}

import 'package:flutter/material.dart';

import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import 'pf_button.dart';
import 'pf_marks.dart';

/// The empty state: mark, title, one line of explanation, one action.
///
/// Left-aligned, not centred — the spec keeps it on the same optical axis as the
/// content that will eventually replace it, so nothing jumps when files arrive.
class PfEmptyState extends StatelessWidget {
  const PfEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Nocturne.space1,
      vertical: Nocturne.space8,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const PfLogoMark(size: 44),
        const SizedBox(height: Nocturne.space4),
        Text(title, style: PdflowType.title.copyWith(fontSize: 16)),
        const SizedBox(height: Nocturne.space2),
        Text(
          message,
          style: PdflowType.body.copyWith(
            fontSize: 13,
            color: const Color(0x8ce9e9ed), // 55%
          ),
        ),
        if (actionLabel != null) ...[
          const SizedBox(height: Nocturne.space4),
          PfButton(label: actionLabel!, onPressed: onAction),
        ],
      ],
    ),
  );
}

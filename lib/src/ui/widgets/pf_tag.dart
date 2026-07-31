import 'package:flutter/material.dart';

import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';

enum PfTagVariant {
  /// Accent fill — the selected filter, "New".
  accent,

  /// Neutral fill — unselected filters, "Archived".
  neutral,

  /// Accent hairline, no fill — "Starred".
  outline,
}

/// A small chip: `11px` text, `3px 10px` padding, radius `sm`+2.
///
/// Doubles as the home screen's filter chip, which is why [onTap] exists — the
/// spec's static tags and its interactive filter row are the same object.
class PfTag extends StatelessWidget {
  const PfTag({
    super.key,
    required this.label,
    this.variant = PfTagVariant.neutral,
    this.onTap,
  });

  final String label;
  final PfTagVariant variant;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (Color? fill, Color foreground, Color? edge) = switch (variant) {
      PfTagVariant.accent => (
        Nocturne.accentTagBg,
        Nocturne.accentTagText,
        null,
      ),
      PfTagVariant.neutral => (
        Nocturne.neutralTagBg,
        const Color(0xfff3f5fe),
        null,
      ),
      PfTagVariant.outline => (null, Nocturne.accent, Nocturne.accent),
    };

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        border: edge == null ? null : Border.all(color: edge),
      ),
      child: Text(
        label,
        style: PdflowType.caption.copyWith(
          color: foreground,
          letterSpacing: 0.22, // .02em
        ),
      ),
    );

    if (onTap == null) return chip;
    return Semantics(
      button: true,
      selected: variant == PfTagVariant.accent,
      child: Material(
        color: Colors.transparent,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          highlightColor: Nocturne.accentWash,
          splashColor: Nocturne.accentWash,
          child: chip,
        ),
      ),
    );
  }
}

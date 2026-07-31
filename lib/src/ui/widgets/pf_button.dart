import 'package:flutter/material.dart';

import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';

/// The four button registers in the spec.
///
/// Note what is missing: there is no filled button. Nocturne uses the accent as
/// an outline and a glow, never a flood, so the primary action is an *outlined*
/// accent button. Reaching for a filled accent button breaks the system.
enum PfButtonVariant {
  /// Accent text on an accent hairline — the one right action on a screen.
  primary,

  /// Primary text on a divider hairline — everything alongside it.
  secondary,

  /// Accent text, no edge — Cancel, and inline links.
  ghost,

  /// Error text on an error hairline — destructive confirmation.
  destructive,
}

/// A text button in one of the [PfButtonVariant] registers.
///
/// Padding follows the spec exactly: `6px 11px` inside the outlined variants and
/// `6px 3px` for ghost, so a ghost button's text optically aligns with body copy
/// instead of being inset by a phantom edge.
class PfButton extends StatelessWidget {
  const PfButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = PfButtonVariant.primary,
    this.icon,
    this.expand = false,
  });

  const PfButton.secondary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = false,
  }) : variant = PfButtonVariant.secondary;

  const PfButton.ghost({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = false,
  }) : variant = PfButtonVariant.ghost;

  const PfButton.destructive({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = false,
  }) : variant = PfButtonVariant.destructive;

  final String label;
  final VoidCallback? onPressed;
  final PfButtonVariant variant;
  final IconData? icon;

  /// Stretch to the available width. Off by default — the spec's buttons hug
  /// their label.
  final bool expand;

  bool get _enabled => onPressed != null;

  Color get _foreground {
    if (!_enabled) return Nocturne.textDisabled;
    return switch (variant) {
      PfButtonVariant.primary || PfButtonVariant.ghost => Nocturne.accent,
      PfButtonVariant.secondary => Nocturne.textPrimary,
      PfButtonVariant.destructive => Nocturne.error,
    };
  }

  Color? get _edge {
    if (variant == PfButtonVariant.ghost) return null;
    if (!_enabled) return Nocturne.divider;
    return switch (variant) {
      PfButtonVariant.primary => Nocturne.accent,
      PfButtonVariant.secondary => Nocturne.divider,
      PfButtonVariant.destructive => Nocturne.error,
      PfButtonVariant.ghost => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final foreground = _foreground;
    final edge = _edge;
    final horizontal = variant == PfButtonVariant.ghost ? 3.0 : 11.0;

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: Nocturne.space2),
        ],
        Text(
          label,
          style: PdflowType.label.copyWith(fontSize: 14, color: foreground),
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: Nocturne.borderMd,
        child: InkWell(
          onTap: onPressed,
          borderRadius: Nocturne.borderMd,
          // The accent wash is the system's own hover/press language.
          highlightColor: Nocturne.accentWash,
          splashColor: Nocturne.accentWash,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: horizontal,
              vertical: 6,
            ),
            constraints: const BoxConstraints(minHeight: 36),
            decoration: BoxDecoration(
              borderRadius: Nocturne.borderMd,
              border: edge == null ? null : Border.all(color: edge),
            ),
            alignment: Alignment.center,
            child: content,
          ),
        ),
      ),
    );
  }
}

/// A 36x36 square icon button on a divider hairline, radius `md`.
///
/// The spec's plain-chrome variant (no edge) is [bare] — used for the header
/// actions, where an outline on every icon would be noise.
class PfIconButton extends StatelessWidget {
  const PfIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.bare = false,
    this.color,
    this.size = 36,
    this.iconSize = 17,
  });

  const PfIconButton.bare({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.color,
    this.size = 32,
    this.iconSize = 17,
  }) : bare = true;

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool bare;
  final Color? color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final foreground = !enabled
        ? Nocturne.textDisabled
        : (color ?? (bare ? Nocturne.textSecondary : Nocturne.textPrimary));

    final button = Material(
      color: Colors.transparent,
      borderRadius: Nocturne.borderMd,
      child: InkWell(
        onTap: onPressed,
        borderRadius: Nocturne.borderMd,
        highlightColor: Nocturne.accentWash,
        splashColor: Nocturne.accentWash,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: Nocturne.borderMd,
            border: bare
                ? null
                : Border.all(
                    color: enabled ? Nocturne.divider : Nocturne.divider,
                  ),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: iconSize, color: foreground),
        ),
      ),
    );

    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// The 52px circular action button.
///
/// Carries both edges the spec asks for: a 1.5px accent border *and* the `md`
/// hairline ring outside it, over the raised fill — so the accent reads as a
/// glowing outline rather than a filled blob.
class PfFab extends StatelessWidget {
  const PfFab({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final fab = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: Nocturne.surfaceRaised,
        shape: BoxShape.circle,
        border: Border.all(color: Nocturne.accent, width: 1.5),
        boxShadow: Nocturne.shadowMd,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          highlightColor: Nocturne.accentWash,
          splashColor: Nocturne.accentWash,
          child: Center(
            child: Icon(icon, size: 20, color: Nocturne.accent),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: tooltip,
      child: tooltip == null ? fab : Tooltip(message: tooltip!, child: fab),
    );
  }
}

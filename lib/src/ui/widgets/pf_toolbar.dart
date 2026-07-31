import 'package:flutter/material.dart';

import '../theme/nocturne.dart';

/// One slot in a [PfToolbar].
class PfToolbarAction {
  const PfToolbarAction({
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Active slots get the accent wash and accent glyph. Everything else stays
  /// secondary — one lit item at a time is the whole point of the component.
  final bool active;
}

/// The floating contextual toolbar: a pill on the raised fill at `md`
/// elevation, holding 38px circular slots.
class PfToolbar extends StatelessWidget {
  const PfToolbar({super.key, required this.actions});

  final List<PfToolbarAction> actions;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: Nocturne.surfaceRaised,
      borderRadius: Nocturne.borderPill,
      boxShadow: Nocturne.shadowMd,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final action in actions) _Slot(action: action),
      ],
    ),
  );
}

class _Slot extends StatelessWidget {
  const _Slot({required this.action});

  final PfToolbarAction action;

  @override
  Widget build(BuildContext context) {
    final enabled = action.onPressed != null;
    final foreground = !enabled
        ? Nocturne.textDisabled
        : action.active
        ? Nocturne.accent
        : const Color(0xb3e9e9ed);

    return Tooltip(
      message: action.tooltip,
      child: Semantics(
        button: true,
        selected: action.active,
        label: action.tooltip,
        child: Container(
          width: 38,
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: action.active ? Nocturne.accentWash : null,
            shape: BoxShape.circle,
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: action.onPressed,
              highlightColor: Nocturne.accentWash,
              splashColor: Nocturne.accentWash,
              child: Center(
                child: Icon(action.icon, size: 17, color: foreground),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

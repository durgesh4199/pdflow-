import 'package:flutter/material.dart';

import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';

/// One segment of a [PfSegmented].
class PfSegment<T> {
  const PfSegment({required this.value, required this.label, this.enabled = true});

  final T value;
  final String label;

  /// Disabled segments still render — the Settings screen shows Light and
  /// System greyed out rather than hiding them, so the absence is legible as
  /// "not yet" instead of "not a thing".
  final bool enabled;
}

/// The spec's segmented control: one divider-hairline container, segments split
/// by internal hairlines, and the selected one carrying an inset accent ring
/// rather than a fill.
class PfSegmented<T> extends StatelessWidget {
  const PfSegmented({
    super.key,
    required this.segments,
    required this.value,
    this.onChanged,
  });

  final List<PfSegment<T>> segments;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: Nocturne.borderMd,
      border: Border.all(color: Nocturne.divider),
    ),
    child: ClipRRect(
      borderRadius: Nocturne.borderMd,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < segments.length; i++)
            _Segment<T>(
              segment: segments[i],
              selected: segments[i].value == value,
              showLeadingDivider: i > 0,
              onTap: segments[i].enabled && onChanged != null
                  ? () => onChanged!(segments[i].value)
                  : null,
            ),
        ],
      ),
    ),
  );
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.selected,
    required this.showLeadingDivider,
    required this.onTap,
  });

  final PfSegment<T> segment;
  final bool selected;
  final bool showLeadingDivider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected
        ? Nocturne.accent
        : segment.enabled
        ? Nocturne.textSecondary
        : Nocturne.textDisabled;

    return Semantics(
      button: segment.enabled,
      selected: selected,
      enabled: segment.enabled,
      label: segment.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          highlightColor: Nocturne.accentWash,
          splashColor: Nocturne.accentWash,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              border: Border(
                left: showLeadingDivider
                    ? const BorderSide(color: Nocturne.divider)
                    : BorderSide.none,
              ),
            ),
            foregroundDecoration: selected
                // The spec's `inset 0 0 0 1px #9184d9` — an accent ring drawn
                // over the segment, so no fill is introduced.
                ? BoxDecoration(border: Border.all(color: Nocturne.accent))
                : null,
            child: Text(
              segment.label,
              style: PdflowType.label.copyWith(
                fontSize: 12,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

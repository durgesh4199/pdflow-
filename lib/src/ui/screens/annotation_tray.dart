import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/editor_mode.dart';
import '../../state/editor_controller.dart';
import '../../state/editor_state.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import '../widgets/pf_button.dart';
import '../widgets/pf_hairline.dart';

/// The five tools the spec's tray exposes, in its order.
///
/// The editor model also has `shape`, `image` and `select`; the spec's tray does
/// not show them, so they stay reachable only through the model. Adding a sixth
/// column here would break the tray's even five-up rhythm.
const _trayTools = <(EditorTool, String, String)>[
  (EditorTool.highlight, 'Highlight', '▧'),
  (EditorTool.draw, 'Draw', '✎'),
  (EditorTool.text, 'Text', 'T'),
  (EditorTool.signature, 'Sign', '∿'),
  (EditorTool.eraser, 'Erase', '▱'),
];

/// Screen 03 — the annotation tray.
///
/// A bottom sheet at `lg` elevation over a scrim, holding the tool row, the ink
/// palette and Cancel / Done. Shown from the viewer; dismissing it returns the
/// document to viewer mode.
class AnnotationTray extends ConsumerWidget {
  const AnnotationTray({super.key});

  /// Presents the tray and leaves the editor in viewer mode once it closes.
  static Future<void> show(BuildContext context, WidgetRef ref) async {
    ref.read(editorControllerProvider.notifier).setMode(EditorMode.editor);
    final kept = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8c161826), // the spec's 55% scrim
      isScrollControlled: true,
      builder: (_) => const AnnotationTray(),
    );
    // Only Done keeps editor mode; Cancel and a swipe-away both go back to
    // reading, so the toolbar's pencil never lies about the current state.
    if (kept != true) {
      ref.read(editorControllerProvider.notifier).setMode(EditorMode.viewer);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorStateProvider);
    if (state == null) return const SizedBox.shrink();

    final controller = ref.read(editorControllerProvider.notifier);

    return Container(
      decoration: const BoxDecoration(
        color: Nocturne.surfaceRaised,
        borderRadius: BorderRadius.vertical(top: Nocturne.radiusLg),
        boxShadow: Nocturne.shadowLgUp,
      ),
      padding: const EdgeInsets.fromLTRB(
        Nocturne.space6,
        12,
        Nocturne.space6,
        Nocturne.space8,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x33e9e9ed),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: Nocturne.space6),
            Row(
              children: [
                for (final (tool, label, glyph) in _trayTools) ...[
                  if (tool != _trayTools.first.$1)
                    const SizedBox(width: Nocturne.space2),
                  Expanded(
                    child: _ToolButton(
                      label: label,
                      glyph: glyph,
                      active: state.tool == tool,
                      onTap: () => controller.setTool(tool),
                    ),
                  ),
                ],
              ],
            ),
            const PfHairline(
              margin: EdgeInsets.only(top: Nocturne.space6, bottom: 14),
            ),
            Text(
              _paletteLabel(state.tool),
              style: PdflowType.kicker.copyWith(
                fontSize: 10,
                letterSpacing: 0.6,
                color: Nocturne.textDisabled,
              ),
            ),
            const SizedBox(height: Nocturne.space4),
            _InkPalette(
              selected: _selectedInk(state),
              enabled: _usesInk(state.tool),
              onSelected: (color) => _applyInk(controller, state, color),
            ),
            const SizedBox(height: Nocturne.space6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                PfButton.ghost(
                  label: 'Cancel',
                  onPressed: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(width: Nocturne.space4),
                PfButton(
                  label: 'Done',
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _paletteLabel(EditorTool tool) => switch (tool) {
    EditorTool.text => 'TEXT COLOR',
    EditorTool.highlight => 'HIGHLIGHT COLOR',
    EditorTool.eraser => 'COLOR',
    _ => 'COLOR',
  };

  /// The eraser and the signature stamp have no colour of their own.
  static bool _usesInk(EditorTool tool) =>
      tool == EditorTool.draw ||
      tool == EditorTool.highlight ||
      tool == EditorTool.text ||
      tool == EditorTool.shape;

  static int _selectedInk(EditorState state) => switch (state.tool) {
    EditorTool.highlight => state.toolSettings.highlightColorArgb,
    EditorTool.text => state.toolSettings.textColorArgb,
    _ => state.toolSettings.inkColorArgb,
  };

  /// Routes the picked swatch to whichever setting the active tool reads, so one
  /// palette drives all of them without the user having to know which is which.
  static void _applyInk(
    EditorController controller,
    EditorState state,
    int argb,
  ) {
    final settings = switch (state.tool) {
      EditorTool.highlight => state.toolSettings.copyWith(
        highlightColorArgb: argb,
      ),
      EditorTool.text => state.toolSettings.copyWith(textColorArgb: argb),
      _ => state.toolSettings.copyWith(inkColorArgb: argb),
    };
    controller.updateToolSettings(settings);
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.label,
    required this.glyph,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String glyph;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Nocturne.accent : Nocturne.textSecondary;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Material(
        color: active ? Nocturne.accentWash : Colors.transparent,
        borderRadius: Nocturne.borderMd,
        child: InkWell(
          onTap: onTap,
          borderRadius: Nocturne.borderMd,
          highlightColor: Nocturne.accentWash,
          splashColor: Nocturne.accentWash,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
            decoration: BoxDecoration(
              borderRadius: Nocturne.borderMd,
              border: Border.all(
                color: active ? Nocturne.accent : Colors.transparent,
              ),
            ),
            child: Column(
              children: [
                Text(
                  glyph,
                  style: TextStyle(
                    fontFamily: PdflowType.family,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1,
                    color: color,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontFamily: PdflowType.family,
                    fontSize: 9,
                    height: 1.2,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InkPalette extends StatelessWidget {
  const _InkPalette({
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final int selected;
  final bool enabled;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : 0.4,
    child: Row(
      children: [
        for (final color in Nocturne.inkPalette) ...[
          if (color != Nocturne.inkPalette.first)
            const SizedBox(width: 10),
          _Swatch(
            color: color,
            // The spec's selected swatch: a raised-fill gap, then an accent
            // ring — a halo rather than a border on the colour itself.
            selected: color.toARGB32() == selected,
            onTap: enabled ? () => onSelected(color.toARGB32()) : null,
          ),
        ],
      ],
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          // Painted back to front, so the wider accent ring has to come first
          // and the raised-fill gap sits on top of it.
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Nocturne.accent,
                    spreadRadius: 4,
                    blurRadius: 0,
                  ),
                  BoxShadow(
                    color: Nocturne.surfaceRaised,
                    spreadRadius: 2,
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
      ),
    ),
  );
}

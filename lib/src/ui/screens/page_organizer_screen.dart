import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/page_edit.dart';
import '../../state/editor_controller.dart';
import '../../state/editor_state.dart';
import '../../state/library_controller.dart';
import '../../state/providers.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import '../widgets/pf_button.dart';
import '../widgets/pf_dialog.dart';
import '../widgets/pf_marks.dart';
import '../widgets/pf_snackbar.dart';

/// Screen 04 — the page organizer.
///
/// A 3-up grid of page tiles with two modes:
///
///  - **Browse** (default): the grid scrolls freely and a tap selects pages for
///    the action bar (rotate, duplicate, extract, insert, delete).
///  - **Rearrange**: toggled on with the header button. Scrolling is replaced by
///    per-page drag-to-reorder — one page moves at a time, never a whole row.
///
/// The two are kept separate on purpose: making every tile draggable in browse
/// mode is what made an ordinary scroll grab a page instead. Every action here is
/// non-destructive to the file on disk; it only changes when the document is
/// exported.
class PageOrganizerScreen extends ConsumerStatefulWidget {
  const PageOrganizerScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<PageOrganizerScreen> createState() =>
      _PageOrganizerScreenState();
}

class _PageOrganizerScreenState extends ConsumerState<PageOrganizerScreen> {
  final _selected = <String>{};
  bool _rearranging = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final open = ref.read(editorStateProvider);
      // The viewer usually has it open already; only load if we arrived here
      // straight from the library.
      if (open?.document.id != widget.documentId) {
        ref.read(editorControllerProvider.notifier).open(widget.documentId);
      }
    });
  }

  /// Selection is tracked by page id, not index, so a reorder or a delete cannot
  /// silently retarget it.
  List<int> get _selectedIndices {
    final project = ref.read(editorStateProvider)?.project;
    if (project == null) return const [];
    final indices = <int>[
      for (var i = 0; i < project.pages.length; i++)
        if (_selected.contains(project.pages[i].id)) i,
    ];
    return indices;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorStateProvider);
    if (state == null) {
      return const Scaffold(
        body: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    // Drop ids that no longer exist, so an undo of a delete does not resurrect
    // a stale selection.
    final live = {for (final page in state.project.pages) page.id};
    _selected.removeWhere((id) => !live.contains(id));

    final hasSelection = _selected.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              selectedCount: _selected.length,
              pageCount: state.pageCount,
              rearranging: _rearranging,
              onToggleRearrange: () => setState(() {
                _rearranging = !_rearranging;
                // Selection is a browse-mode idea; clear it entering reorder so
                // the two modes never show conflicting affordances.
                if (_rearranging) _selected.clear();
              }),
              onCancel: () {
                if (hasSelection) {
                  setState(_selected.clear);
                } else {
                  Navigator.of(context).maybePop();
                }
              },
              onDone: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: _PageGrid(
                state: state,
                documentId: widget.documentId,
                rearranging: _rearranging,
                selected: _selected,
                onToggle: (pageId) => setState(() {
                  if (!_selected.remove(pageId)) _selected.add(pageId);
                }),
                onReorder: (from, to) {
                  ref
                      .read(editorControllerProvider.notifier)
                      .movePage(from, to);
                },
              ),
            ),
            if (_rearranging)
              const _RearrangeHint()
            else
              _ActionBar(
                enabled: hasSelection,
                onRotate: _rotate,
                onDuplicate: _duplicate,
                onExtract: _extract,
                onDelete: _delete,
                onInsertBlank: _insertBlank,
              ),
          ],
        ),
      ),
    );
  }

  void _rotate() {
    final controller = ref.read(editorControllerProvider.notifier);
    for (final index in _selectedIndices) {
      controller.rotatePage(index);
    }
    _report('Rotated ${_selected.length} ${_pageWord(_selected.length)}');
  }

  void _duplicate() {
    final controller = ref.read(editorControllerProvider.notifier);
    // Back to front: duplicating shifts every later index by one.
    for (final index in _selectedIndices.reversed) {
      controller.duplicatePage(index);
    }
    _report('Duplicated ${_selected.length} ${_pageWord(_selected.length)}');
    setState(_selected.clear);
  }

  Future<void> _delete() async {
    final count = _selected.length;
    final state = ref.read(editorStateProvider);
    if (state == null) return;

    if (count >= state.pageCount) {
      _report("A PDF can't have zero pages", isError: true);
      return;
    }

    final confirmed = await PfDialog.confirm(
      context,
      title: count == 1 ? 'Delete this page?' : 'Delete $count pages?',
      message: "This can't be undone once the file is saved.",
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final controller = ref.read(editorControllerProvider.notifier);
    controller.deletePages(_selectedIndices.toSet());
    setState(_selected.clear);
    if (!mounted) return;
    showPfSnackBar(
      context,
      count == 1 ? 'Page deleted' : '$count pages deleted',
      actionLabel: 'Undo',
      onAction: controller.undo,
    );
  }

  Future<void> _extract() async {
    final indices = _selectedIndices;
    if (indices.isEmpty) return;
    final state = ref.read(editorStateProvider);
    if (state == null) return;

    // Extract reads the stored file, so it works on original page indices.
    final sourceIndices = <int>[
      for (final index in indices)
        if (!state.project.pages[index].isBlank)
          state.project.pages[index].sourceIndex,
    ];
    if (sourceIndices.isEmpty) {
      _report('Blank pages cannot be extracted', isError: true);
      return;
    }

    try {
      final created = await ref
          .read(libraryControllerProvider.notifier)
          .splitOut(widget.documentId, sourceIndices);
      if (!mounted) return;
      setState(_selected.clear);
      showPfSnackBar(context, 'Extracted to ${created.title}');
    } on Object catch (error) {
      if (mounted) showPfError(context, error);
    }
  }

  void _insertBlank() {
    final indices = _selectedIndices;
    final at = indices.isEmpty ? null : indices.last + 1;
    final controller = ref.read(editorControllerProvider.notifier);
    controller.insertBlankPage(at ?? ref.read(editorStateProvider)!.pageCount);
    _report('Blank page added');
  }

  void _report(String message, {bool isError = false}) {
    if (!mounted) return;
    showPfSnackBar(context, message, isError: isError);
  }

  static String _pageWord(int count) => count == 1 ? 'page' : 'pages';
}

class _Header extends StatelessWidget {
  const _Header({
    required this.selectedCount,
    required this.pageCount,
    required this.rearranging,
    required this.onToggleRearrange,
    required this.onCancel,
    required this.onDone,
  });

  final int selectedCount;
  final int pageCount;
  final bool rearranging;
  final VoidCallback onToggleRearrange;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
    child: Row(
      children: [
        PfButton.ghost(label: 'Cancel', onPressed: onCancel),
        Expanded(
          child: Text(
            rearranging
                ? 'Rearrange'
                : selectedCount == 0
                ? '$pageCount ${pageCount == 1 ? 'page' : 'pages'}'
                : '$selectedCount selected',
            textAlign: TextAlign.center,
            style: PdflowType.label.copyWith(fontSize: 14),
          ),
        ),
        // The reorder toggle lives where a browse-mode Done would; in rearrange
        // mode the same button reads "Done" and drops back to browsing.
        _RearrangeToggle(active: rearranging, onTap: onToggleRearrange),
        if (!rearranging) ...[
          const SizedBox(width: Nocturne.space2),
          PfButton.ghost(label: 'Done', onPressed: onDone),
        ],
      ],
    ),
  );
}

/// The browse/rearrange switch. An outlined pill that fills with the accent wash
/// while reordering is live, so the mode is always legible.
class _RearrangeToggle extends StatelessWidget {
  const _RearrangeToggle({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Nocturne.accent : Nocturne.textSecondary;
    return Semantics(
      button: true,
      toggled: active,
      label: active ? 'Finish rearranging' : 'Rearrange pages',
      child: Material(
        color: active ? Nocturne.accentWash : Colors.transparent,
        borderRadius: Nocturne.borderMd,
        child: InkWell(
          onTap: onTap,
          borderRadius: Nocturne.borderMd,
          highlightColor: Nocturne.accentWash,
          splashColor: Nocturne.accentWash,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: Nocturne.borderMd,
              border: Border.all(
                color: active ? Nocturne.accent : Nocturne.divider,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.swap_vert, size: 16, color: color),
                const SizedBox(width: 5),
                Text(
                  active ? 'Done' : 'Reorder',
                  style: PdflowType.label.copyWith(fontSize: 12, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The page grid. In browse mode a plain scrolling grid whose tiles select; in
/// rearrange mode the same tiles become draggable reorder targets.
class _PageGrid extends ConsumerWidget {
  const _PageGrid({
    required this.state,
    required this.documentId,
    required this.rearranging,
    required this.selected,
    required this.onToggle,
    required this.onReorder,
  });

  final EditorState state;
  final String documentId;
  final bool rearranging;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final void Function(int from, int to) onReorder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages = state.project.pages;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      // Keys tiles to page ids so a reorder animates the moved tile, not every
      // tile after it.
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 9,
        mainAxisSpacing: 9,
        childAspectRatio: 0.72,
      ),
      itemCount: pages.length,
      itemBuilder: (context, index) {
        final page = pages[index];
        final tile = _PageTile(
          key: ValueKey('tile-${page.id}'),
          index: index,
          page: page,
          documentId: documentId,
          selected: selected.contains(page.id),
          rearranging: rearranging,
          onTap: rearranging ? null : () => onToggle(page.id),
        );

        if (!rearranging) return tile;

        // Rearrange mode: each tile is both a drag source (long-press to lift a
        // single page) and a drop target (release over another tile to move
        // there). One page moves — never a row of three.
        return DragTarget<int>(
          onWillAcceptWithDetails: (details) => details.data != index,
          onAcceptWithDetails: (details) => onReorder(details.data, index),
          builder: (context, candidate, rejected) {
            final highlighted = candidate.isNotEmpty;
            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                border: Border.all(
                  color: highlighted ? Nocturne.accent : Colors.transparent,
                  width: 2,
                ),
              ),
              child: LongPressDraggable<int>(
                data: index,
                feedback: _DragFeedback(
                  page: page,
                  documentId: documentId,
                ),
                childWhenDragging: Opacity(opacity: 0.3, child: tile),
                child: tile,
              ),
            );
          },
        );
      },
    );
  }
}

/// A hint that replaces the action bar while reordering, so the docked strip
/// never looks empty or disabled.
class _RearrangeHint extends StatelessWidget {
  const _RearrangeHint();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      color: Nocturne.surfaceRaised,
      boxShadow: Nocturne.shadowMdUp,
    ),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(
          Icons.touch_app_outlined,
          size: 16,
          color: Nocturne.textSecondary,
        ),
        const SizedBox(width: 8),
        Text(
          'Hold a page, then drag it to reorder',
          style: PdflowType.caption.copyWith(
            fontSize: 11,
            color: Nocturne.textSecondary,
          ),
        ),
      ],
    ),
  );
}

/// The tile shown under the finger while dragging: a compact copy of the page
/// thumbnail lifted onto the `lg` elevation.
class _DragFeedback extends ConsumerWidget {
  const _DragFeedback({required this.page, required this.documentId});

  final PageEdit page;
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnail = page.isBlank
        ? null
        : ref
              .watch(
                pageThumbnailProvider((
                  documentId: documentId,
                  pageNumber: page.sourceIndex + 1,
                )),
              )
              .value;
    return Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.9,
        child: Container(
          width: 92,
          height: 128,
          decoration: BoxDecoration(
            color: Nocturne.surfaceRaised,
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            border: Border.all(color: Nocturne.accent, width: 2),
            boxShadow: Nocturne.shadowLg,
          ),
          clipBehavior: Clip.antiAlias,
          child: thumbnail != null
              ? RotatedBox(
                  quarterTurns: page.quarterTurns,
                  child: Image.file(thumbnail, fit: BoxFit.contain),
                )
              : const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: PfPageLines(),
                  ),
                ),
        ),
      ),
    );
  }
}

class _PageTile extends ConsumerWidget {
  const _PageTile({
    super.key,
    required this.index,
    required this.page,
    required this.documentId,
    required this.selected,
    required this.rearranging,
    required this.onTap,
  });

  final int index;
  final PageEdit page;
  final String documentId;
  final bool selected;
  final bool rearranging;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnail = page.isBlank
        ? null
        : ref
              .watch(
                pageThumbnailProvider((
                  documentId: documentId,
                  pageNumber: page.sourceIndex + 1,
                )),
              )
              .value;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Page ${index + 1}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: Nocturne.surfaceRaised,
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            border: Border.all(
              color: selected ? Nocturne.accent : Nocturne.divider,
              width: selected ? 2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(5)),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (thumbnail != null)
                  // Quarter turns come from the project, so a rotated page
                  // looks rotated here before anything is written to disk.
                  RotatedBox(
                    quarterTurns: page.quarterTurns,
                    child: Image.file(
                      thumbnail,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  )
                else if (page.isBlank)
                  const SizedBox.shrink()
                else
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: PfPageLines(),
                  ),
                if (page.hasAnnotations)
                  Positioned(
                    left: 6,
                    right: 6,
                    bottom: 16,
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        color: Nocturne.accent,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                // Browse mode shows the selection check; rearrange mode shows a
                // grip so the tile reads as draggable.
                if (rearranging)
                  const Positioned(
                    top: 5,
                    right: 5,
                    child: Icon(
                      Icons.drag_indicator,
                      size: 15,
                      color: Nocturne.accent,
                    ),
                  )
                else
                  Positioned(
                    top: 6,
                    left: 6,
                    child: _Check(selected: selected),
                  ),
                Positioned(
                  left: 6,
                  bottom: 4,
                  child: Text(
                    '${index + 1}',
                    style: PdflowType.caption.copyWith(
                      fontSize: 10,
                      color: Nocturne.textDisabled,
                    ),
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

class _Check extends StatelessWidget {
  const _Check({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    decoration: BoxDecoration(
      color: selected ? Nocturne.accent : Colors.transparent,
      shape: BoxShape.circle,
      border: Border.all(
        color: selected ? Nocturne.accent : const Color(0x59e9e9ed),
        width: selected ? 1 : 1.5,
      ),
    ),
    child: selected
        ? const Icon(Icons.check, size: 10, color: Nocturne.bg)
        : null,
  );
}

/// The docked action bar. Every label is a verb, and Delete is the only one that
/// takes the error token.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.enabled,
    required this.onRotate,
    required this.onDuplicate,
    required this.onExtract,
    required this.onDelete,
    required this.onInsertBlank,
  });

  final bool enabled;
  final VoidCallback onRotate;
  final VoidCallback onDuplicate;
  final VoidCallback onExtract;
  final VoidCallback onDelete;
  final VoidCallback onInsertBlank;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Nocturne.surfaceRaised,
      boxShadow: Nocturne.shadowMdUp,
    ),
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 20),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _Action(
          icon: Icons.rotate_right,
          label: 'Rotate',
          onPressed: enabled ? onRotate : null,
        ),
        _Action(
          icon: Icons.content_copy_outlined,
          label: 'Duplicate',
          onPressed: enabled ? onDuplicate : null,
        ),
        _Action(
          icon: Icons.open_in_new,
          label: 'Extract',
          onPressed: enabled ? onExtract : null,
        ),
        _Action(
          icon: Icons.note_add_outlined,
          label: 'Insert',
          onPressed: onInsertBlank,
        ),
        _Action(
          icon: Icons.delete_outline,
          label: 'Delete',
          destructive: true,
          onPressed: enabled ? onDelete : null,
        ),
      ],
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = !enabled
        ? Nocturne.textDisabled
        : destructive
        ? Nocturne.error
        : const Color(0xbfe9e9ed); // 75%

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: Nocturne.borderMd,
        highlightColor: Nocturne.accentWash,
        splashColor: Nocturne.accentWash,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: PdflowType.caption.copyWith(
                  fontSize: 10,
                  color: enabled && !destructive
                      ? const Color(0xa6e9e9ed) // 65%
                      : color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Renders one page's thumbnail for the organizer grid.
final pageThumbnailProvider = FutureProvider.family<
  File?,
  ({String documentId, int pageNumber})
>((ref, key) async {
  final library = ref.watch(libraryRepositoryProvider);
  final document = await library.byId(key.documentId);
  if (document == null) return null;
  final path = ref.read(fileStorageProvider).libraryFile(document.fileName).path;
  return ref.read(thumbnailProvider).thumbnail(
    key.documentId,
    path,
    pageNumber: key.pageNumber,
    size: 320,
  );
});

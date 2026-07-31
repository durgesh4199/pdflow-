import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions.dart';
import '../../models/document_meta.dart';
import '../../state/library_controller.dart';
import '../../state/providers.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import '../widgets/pf_button.dart';
import '../widgets/pf_dialog.dart';
import '../widgets/pf_empty_state.dart';
import '../widgets/pf_file_tile.dart';
import '../widgets/pf_hairline.dart';
import '../widgets/pf_marks.dart';
import '../widgets/pf_search_field.dart';
import '../widgets/pf_skeleton.dart';
import '../widgets/pf_snackbar.dart';
import '../widgets/pf_tag.dart';
import 'page_organizer_screen.dart';
import 'settings_screen.dart';
import 'viewer_screen.dart';

/// Which slice of the library the filter row is showing.
///
/// The spec's third chip is "Folders". There is no folder model — documents are
/// a flat list with tags — so this pass uses "Edited" for the same slot: the
/// documents with unsaved annotation work, which is the cut a user actually
/// needs mid-task. Folders would need a real container model first.
enum LibraryFilter {
  recent('Recent'),
  starred('Starred'),
  edited('Edited');

  const LibraryFilter(this.label);

  final String label;
}

class LibraryFilterController extends Notifier<LibraryFilter> {
  @override
  LibraryFilter build() => LibraryFilter.recent;

  void set(LibraryFilter filter) => state = filter;
}

final libraryFilterProvider =
    NotifierProvider<LibraryFilterController, LibraryFilter>(
      LibraryFilterController.new,
    );

/// Screen 01 — Home.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(libraryControllerProvider);
    final query = ref.watch(librarySearchProvider);
    final filter = ref.watch(libraryFilterProvider);
    final documents = _applyFilter(ref.watch(visibleDocumentsProvider), filter);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                _Header(
                  onSort: () => _showSortSheet(context, ref),
                  onSettings: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, Nocturne.space3, 14, 0),
                  child: PfSearchField(
                    value: query,
                    onChanged: ref.read(librarySearchProvider.notifier).set,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    14,
                    Nocturne.space3,
                    14,
                    Nocturne.space4,
                  ),
                  child: Row(
                    children: [
                      for (final option in LibraryFilter.values) ...[
                        if (option != LibraryFilter.values.first)
                          const SizedBox(width: Nocturne.space3),
                        PfTag(
                          label: option.label,
                          variant: option == filter
                              ? PfTagVariant.accent
                              : PfTagVariant.neutral,
                          onTap: () => ref
                              .read(libraryFilterProvider.notifier)
                              .set(option),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: switch (async) {
                    AsyncLoading() => const _LoadingGrid(),
                    AsyncError(:final error) => _ErrorPane(
                      error: error,
                      onRetry: () =>
                          ref.read(libraryControllerProvider.notifier).refresh(),
                    ),
                    _ =>
                      documents.isEmpty
                          ? _EmptyPane(
                              hasQuery: query.isNotEmpty,
                              filter: filter,
                              onImport: () => _import(context, ref),
                            )
                          : _FileGrid(documents: documents),
                  },
                ),
              ],
            ),
            Positioned(
              right: Nocturne.space6,
              bottom: Nocturne.space6,
              child: PfFab(
                icon: Icons.add,
                tooltip: 'Import a PDF',
                onPressed: () => _import(context, ref),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static List<DocumentMeta> _applyFilter(
    List<DocumentMeta> documents,
    LibraryFilter filter,
  ) => switch (filter) {
    LibraryFilter.recent => documents,
    LibraryFilter.starred => [
      for (final document in documents)
        if (document.isFavorite) document,
    ],
    LibraryFilter.edited => [
      for (final document in documents)
        if (document.hasEdits) document,
    ],
  };

  static Future<void> _import(BuildContext context, WidgetRef ref) async {
    final failures = <String>[];
    try {
      final imported = await ref
          .read(libraryControllerProvider.notifier)
          .importFromPicker(
            onError: (fileName, _) => failures.add(fileName),
          );
      if (!context.mounted) return;
      if (failures.isNotEmpty) {
        showPfSnackBar(
          context,
          failures.length == 1
              ? "${failures.first} couldn't be imported"
              : "${failures.length} files couldn't be imported",
          isError: true,
        );
      } else if (imported.length == 1) {
        showPfSnackBar(context, 'Imported ${imported.first.title}');
      } else if (imported.length > 1) {
        showPfSnackBar(context, 'Imported ${imported.length} files');
      }
    } on Object catch (error) {
      if (context.mounted) showPfError(context, error);
    }
  }

  static Future<void> _showSortSheet(BuildContext context, WidgetRef ref) async {
    final current = ref.read(librarySortProvider);
    final selected = await showModalBottomSheet<LibrarySort>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _SortSheet(current: current),
    );
    if (selected != null) {
      ref.read(librarySortProvider.notifier).set(selected);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSort, required this.onSettings});

  final VoidCallback onSort;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, Nocturne.space3, 14, Nocturne.space1),
    child: Row(
      children: [
        const PfLogoMark(),
        const SizedBox(width: Nocturne.space4),
        Expanded(
          child: Text('PDFlow', style: PdflowType.title.copyWith(fontSize: 16)),
        ),
        PfIconButton.bare(
          icon: Icons.tune,
          tooltip: 'Sort',
          onPressed: onSort,
        ),
        PfIconButton.bare(
          icon: Icons.settings_outlined,
          tooltip: 'Settings',
          onPressed: onSettings,
        ),
      ],
    ),
  );
}

class _FileGrid extends ConsumerWidget {
  const _FileGrid({required this.documents});

  final List<DocumentMeta> documents;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GridView.builder(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      // Cover at 0.78 plus two lines of text and the tile's own padding.
      childAspectRatio: 0.62,
    ),
    itemCount: documents.length,
    itemBuilder: (context, index) {
      final document = documents[index];
      return _ThumbnailTile(
        document: document,
        onTap: () => _open(context, ref, document),
        onLongPress: () => _showActions(context, ref, document),
      );
    },
  );

  static Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    DocumentMeta document,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ViewerScreen(documentId: document.id)),
    );
  }

  static Future<void> _showActions(
    BuildContext context,
    WidgetRef ref,
    DocumentMeta document,
  ) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _DocumentActionsSheet(
      document: document,
      onRename: () async {
        Navigator.of(sheetContext).pop();
        final title = await PfPromptDialog.show(
          context,
          title: 'Rename',
          initialValue: document.title,
        );
        if (title != null) {
          await ref
              .read(libraryControllerProvider.notifier)
              .rename(document.id, title);
        }
      },
      onToggleStar: () {
        Navigator.of(sheetContext).pop();
        ref
            .read(libraryControllerProvider.notifier)
            .toggleFavorite(document.id);
      },
      onOrganize: () {
        Navigator.of(sheetContext).pop();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PageOrganizerScreen(documentId: document.id),
          ),
        );
      },
      onDelete: () async {
        Navigator.of(sheetContext).pop();
        final confirmed = await PfDialog.confirm(
          context,
          title: 'Delete ${document.title}?',
          message:
              'The file and every annotation on it will be removed from this device.',
          confirmLabel: 'Delete',
          destructive: true,
        );
        if (!confirmed) return;
        try {
          await ref
              .read(libraryControllerProvider.notifier)
              .delete(document.id);
          if (context.mounted) {
            showPfSnackBar(context, 'Deleted ${document.title}');
          }
        } on Object catch (error) {
          if (context.mounted) showPfError(context, error);
        }
      },
    ),
  );
}

/// Resolves a tile's cover lazily, so opening the library does not block on
/// rendering every first page.
class _ThumbnailTile extends ConsumerWidget {
  const _ThumbnailTile({
    required this.document,
    required this.onTap,
    required this.onLongPress,
  });

  final DocumentMeta document;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cover = ref.watch(documentCoverProvider(document.id));
    return PfFileTile(
      document: document,
      thumbnail: cover.value,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// Renders (or reuses) the cover image for one document.
final documentCoverProvider = FutureProvider.family<File?, String>((
  ref,
  documentId,
) async {
  final library = ref.watch(libraryRepositoryProvider);
  final document = await library.byId(documentId);
  if (document == null) return null;
  final path = ref.read(fileStorageProvider).libraryFile(document.fileName).path;
  return ref.read(thumbnailProvider).thumbnail(documentId, path);
});

class _LoadingGrid extends StatelessWidget {
  const _LoadingGrid();

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
    physics: const NeverScrollableScrollPhysics(),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.62,
    ),
    itemCount: 4,
    itemBuilder: (context, index) => PfSkeletonTile(phase: index * 0.125),
  );
}

class _EmptyPane extends StatelessWidget {
  const _EmptyPane({
    required this.hasQuery,
    required this.filter,
    required this.onImport,
  });

  final bool hasQuery;
  final LibraryFilter filter;
  final VoidCallback onImport;

  /// Four different empty states, because "no results" and "no files at all"
  /// need different next steps — and only the last one has an action to offer.
  ({String title, String message, String? action}) get _copy {
    if (hasQuery) {
      return (
        title: 'No matches',
        message: 'Nothing here matches that search.',
        action: null,
      );
    }
    return switch (filter) {
      LibraryFilter.starred => (
        title: 'Nothing starred',
        message: 'Long-press a file to star it and keep it close.',
        action: null,
      ),
      LibraryFilter.edited => (
        title: 'No edits in progress',
        message: 'Files you annotate collect here until you export them.',
        action: null,
      ),
      LibraryFilter.recent => (
        title: 'No files yet',
        message: 'Import a PDF to start reading and annotating.',
        action: 'Import a PDF',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final copy = _copy;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 90),
      child: PfEmptyState(
        title: copy.title,
        message: copy.message,
        actionLabel: copy.action,
        onAction: onImport,
      ),
    );
  }
}

class _ErrorPane extends StatelessWidget {
  const _ErrorPane({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  // Switching on the value sidesteps field promotion, which does not apply to
  // public fields.
  String get _message => switch (error) {
    PdfEditorException(:final message) => message,
    _ => 'The index file may be damaged.',
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline, color: Nocturne.error, size: 28),
        const SizedBox(height: Nocturne.space4),
        Text('Your library could not be read', style: PdflowType.title),
        const SizedBox(height: Nocturne.space2),
        Text(
          _message,
          style: PdflowType.body.copyWith(
            fontSize: 13,
            color: Nocturne.textSecondary,
          ),
        ),
        const SizedBox(height: Nocturne.space6),
        PfButton(label: 'Try again', onPressed: onRetry),
      ],
    ),
  );
}

class _SortSheet extends StatelessWidget {
  const _SortSheet({required this.current});

  final LibrarySort current;

  static const _labels = {
    LibrarySort.recentlyUpdated: 'Last edited',
    LibrarySort.recentlyImported: 'Recently added',
    LibrarySort.titleAsc: 'Name, A–Z',
    LibrarySort.titleDesc: 'Name, Z–A',
    LibrarySort.size: 'Largest first',
  };

  @override
  Widget build(BuildContext context) => _Sheet(
    title: 'Sort by',
    children: [
      for (final entry in _labels.entries)
        _SheetRow(
          icon: entry.key == current ? Icons.check : null,
          label: entry.value,
          selected: entry.key == current,
          onTap: () => Navigator.of(context).pop(entry.key),
        ),
    ],
  );
}

class _DocumentActionsSheet extends StatelessWidget {
  const _DocumentActionsSheet({
    required this.document,
    required this.onRename,
    required this.onToggleStar,
    required this.onOrganize,
    required this.onDelete,
  });

  final DocumentMeta document;
  final VoidCallback onRename;
  final VoidCallback onToggleStar;
  final VoidCallback onOrganize;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => _Sheet(
    title: document.title,
    subtitle: document.tileMeta,
    children: [
      _SheetRow(
        icon: Icons.drive_file_rename_outline,
        label: 'Rename',
        onTap: onRename,
      ),
      _SheetRow(
        icon: document.isFavorite ? Icons.star_rounded : Icons.star_outline,
        label: document.isFavorite ? 'Remove star' : 'Star',
        onTap: onToggleStar,
      ),
      _SheetRow(
        icon: Icons.grid_view_outlined,
        label: 'Organize pages',
        onTap: onOrganize,
      ),
      _SheetRow(
        icon: Icons.delete_outline,
        label: 'Delete',
        destructive: true,
        onTap: onDelete,
      ),
    ],
  );
}

/// The shared bottom-sheet shell: `lg` radius on top, raised fill, grab handle.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Nocturne.surfaceRaised,
      borderRadius: BorderRadius.vertical(top: Nocturne.radiusLg),
      boxShadow: Nocturne.shadowLgUp,
    ),
    padding: const EdgeInsets.only(top: 12, bottom: Nocturne.space8),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Nocturne.space6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PdflowType.title.copyWith(fontSize: 16),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: Nocturne.space1),
                  Text(
                    subtitle!,
                    style: PdflowType.caption.copyWith(
                      color: Nocturne.textDisabled,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const PfHairline(margin: EdgeInsets.symmetric(vertical: 12)),
          ...children,
        ],
      ),
    ),
  );
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.label,
    this.icon,
    this.onTap,
    this.destructive = false,
    this.selected = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool destructive;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Nocturne.error
        : selected
        ? Nocturne.accent
        : Nocturne.textPrimary;

    return InkWell(
      onTap: onTap,
      highlightColor: Nocturne.accentWash,
      splashColor: Nocturne.accentWash,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Nocturne.space6,
          vertical: 12,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: icon == null
                  ? null
                  : Icon(icon, size: 18, color: color),
            ),
            Text(
              label,
              style: PdflowType.body.copyWith(fontSize: 14, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/document_meta.dart';
import 'providers.dart';

/// The document library list and the operations the library screen offers.
class LibraryController extends AsyncNotifier<List<DocumentMeta>> {
  @override
  Future<List<DocumentMeta>> build() =>
      ref.read(libraryRepositoryProvider).all();

  /// Re-reads the index from disk.
  Future<void> refresh() async {
    ref.read(libraryRepositoryProvider).invalidate();
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(libraryRepositoryProvider).all(),
    );
  }

  /// Opens the system picker and imports whatever the user chose.
  ///
  /// Returns the documents that made it in; [onError] reports the ones that did
  /// not, so a single bad file does not hide the successful imports.
  Future<List<DocumentMeta>> importFromPicker({
    void Function(String fileName, Object error)? onError,
  }) async {
    final imported = await ref
        .read(pdfImportProvider)
        .importFromPicker(onError: onError);
    if (imported.isNotEmpty) {
      state = AsyncValue.data(await ref.read(libraryRepositoryProvider).all());
    }
    return imported;
  }

  /// Imports a specific file — used for "open with" intents and drag-and-drop.
  Future<DocumentMeta> importFile(String path, {String? title}) async {
    final document = await ref
        .read(pdfImportProvider)
        .importFile(path, title: title);
    state = AsyncValue.data(await ref.read(libraryRepositoryProvider).all());
    return document;
  }

  Future<void> rename(String documentId, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final documents = await ref
        .read(libraryRepositoryProvider)
        .mutate(documentId, (meta) => meta.copyWith(title: trimmed));
    state = AsyncValue.data(documents);
  }

  Future<void> toggleFavorite(String documentId) async {
    final documents = await ref
        .read(libraryRepositoryProvider)
        .mutate(
          documentId,
          (meta) => meta.copyWith(isFavorite: !meta.isFavorite),
        );
    state = AsyncValue.data(documents);
  }

  Future<void> setTags(String documentId, List<String> tags) async {
    final documents = await ref
        .read(libraryRepositoryProvider)
        .mutate(documentId, (meta) => meta.copyWith(tags: tags));
    state = AsyncValue.data(documents);
  }

  /// Deletes the index row, the PDF, its project and its thumbnails.
  Future<void> delete(String documentId) async {
    final repository = ref.read(libraryRepositoryProvider);
    final document = await repository.byId(documentId);
    final documents = await repository.remove(documentId);
    if (document != null) {
      await ref.read(fileStorageProvider).deleteDocumentFiles(
        documentId: document.id,
        fileName: document.fileName,
      );
    }
    state = AsyncValue.data(documents);
  }

  Future<void> deleteAll(Set<String> documentIds) async {
    final repository = ref.read(libraryRepositoryProvider);
    final storage = ref.read(fileStorageProvider);
    final targets = [
      for (final document in await repository.all())
        if (documentIds.contains(document.id)) document,
    ];
    final documents = await repository.removeAll(documentIds);
    for (final document in targets) {
      await storage.deleteDocumentFiles(
        documentId: document.id,
        fileName: document.fileName,
      );
    }
    state = AsyncValue.data(documents);
  }

  /// Concatenates several documents into a new library entry.
  Future<DocumentMeta> merge(List<String> documentIds, {String? title}) async {
    final repository = ref.read(libraryRepositoryProvider);
    final documents = <DocumentMeta>[];
    // Preserve the order the user selected them in.
    for (final id in documentIds) {
      documents.add(await repository.requireById(id));
    }
    final merged = await ref
        .read(pdfExportProvider)
        .mergeDocuments(documents, title: title);
    state = AsyncValue.data(await repository.all());
    return merged;
  }

  /// Extracts pages into a new document, leaving the source untouched.
  Future<DocumentMeta> splitOut(
    String documentId,
    List<int> pageIndices, {
    String? title,
  }) async {
    final repository = ref.read(libraryRepositoryProvider);
    final document = await repository.requireById(documentId);
    final created = await ref
        .read(pdfExportProvider)
        .splitOut(document, pageIndices, title: title);
    state = AsyncValue.data(await repository.all());
    return created;
  }

  /// Deletes files no index row references, then drops every regenerable cache.
  ///
  /// Recovers space after a crash between writing a file and its index entry.
  /// Returns the number of orphaned files removed.
  Future<int> cleanUpStorage() async {
    final repository = ref.read(libraryRepositoryProvider);
    final removed = await ref.read(fileStorageProvider).pruneOrphans(
      knownPdfNames: {
        for (final document in await repository.all()) document.fileName,
      },
      knownSignatureNames:
          await ref.read(signatureRepositoryProvider).knownFileNames(),
    );
    // Thumbnails and staged exports are rebuilt on demand.
    await ref.read(appPathsProvider).clearCaches();
    return removed;
  }
}

final libraryControllerProvider =
    AsyncNotifierProvider<LibraryController, List<DocumentMeta>>(
      LibraryController.new,
    );

/// Current sort order of the library list.
class LibrarySortController extends Notifier<LibrarySort> {
  @override
  LibrarySort build() => LibrarySort.recentlyUpdated;

  void set(LibrarySort sort) => state = sort;
}

final librarySortProvider =
    NotifierProvider<LibrarySortController, LibrarySort>(
      LibrarySortController.new,
    );

/// Current search text.
class LibrarySearchController extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;

  void clear() => state = '';
}

final librarySearchProvider =
    NotifierProvider<LibrarySearchController, String>(
      LibrarySearchController.new,
    );

/// The list the library screen actually renders: filtered, then sorted.
///
/// Derived rather than stored so search and sort can never drift out of step
/// with the underlying index.
final visibleDocumentsProvider = Provider<List<DocumentMeta>>((ref) {
  final documents = ref.watch(libraryControllerProvider).value ?? const [];
  final query = ref.watch(librarySearchProvider).trim().toLowerCase();
  final sort = ref.watch(librarySortProvider);

  final filtered = query.isEmpty
      ? documents
      : [
          for (final document in documents)
            if (document.title.toLowerCase().contains(query) ||
                (document.originalFileName ?? '').toLowerCase().contains(query) ||
                document.tags.any((tag) => tag.toLowerCase().contains(query)))
              document,
        ];

  return sortDocuments(filtered, sort);
});

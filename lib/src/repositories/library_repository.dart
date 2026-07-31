import '../core/app_paths.dart';
import '../core/exceptions.dart';
import '../core/json_store.dart';
import '../models/document_meta.dart';

/// The document library index.
///
/// A single JSON file rather than a database: the list is small, always read in
/// full, and a plain file keeps the app free of native database dependencies and
/// migration machinery.
class LibraryRepository {
  LibraryRepository(this.paths) : _store = JsonStore(paths.libraryIndex);

  final AppPaths paths;
  final JsonStore _store;

  /// In-memory copy of the index, so repeated reads during a session are free.
  List<DocumentMeta>? _cache;

  Future<List<DocumentMeta>> all() async {
    final cached = _cache;
    if (cached != null) return cached;
    final rows = await _store.readObjectList();
    final documents = [for (final row in rows) DocumentMeta.fromJson(row)];
    _cache = documents;
    return documents;
  }

  Future<DocumentMeta?> byId(String documentId) async {
    for (final document in await all()) {
      if (document.id == documentId) return document;
    }
    return null;
  }

  Future<DocumentMeta> requireById(String documentId) async {
    final document = await byId(documentId);
    if (document == null) {
      throw NotFoundException('That document is no longer in your library.');
    }
    return document;
  }

  Future<List<DocumentMeta>> add(DocumentMeta document) async {
    final documents = [...await all(), document];
    await _persist(documents);
    return documents;
  }

  Future<List<DocumentMeta>> update(DocumentMeta document) async {
    final documents = [...await all()];
    final index = documents.indexWhere((item) => item.id == document.id);
    if (index == -1) {
      documents.add(document);
    } else {
      documents[index] = document;
    }
    await _persist(documents);
    return documents;
  }

  /// Applies a change to one row without the caller having to fetch it first.
  Future<List<DocumentMeta>> mutate(
    String documentId,
    DocumentMeta Function(DocumentMeta) transform,
  ) async {
    final documents = [...await all()];
    final index = documents.indexWhere((item) => item.id == documentId);
    if (index == -1) {
      throw NotFoundException('That document is no longer in your library.');
    }
    documents[index] = transform(documents[index]);
    await _persist(documents);
    return documents;
  }

  Future<List<DocumentMeta>> remove(String documentId) async {
    final documents = [
      for (final document in await all())
        if (document.id != documentId) document,
    ];
    await _persist(documents);
    return documents;
  }

  Future<List<DocumentMeta>> removeAll(Set<String> documentIds) async {
    final documents = [
      for (final document in await all())
        if (!documentIds.contains(document.id)) document,
    ];
    await _persist(documents);
    return documents;
  }

  /// Forces the next read to go back to disk.
  void invalidate() => _cache = null;

  Future<void> _persist(List<DocumentMeta> documents) async {
    await _store.write([for (final document in documents) document.toJson()]);
    _cache = documents;
  }
}

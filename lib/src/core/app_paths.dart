import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Every directory and index file the app owns, resolved once at startup.
///
/// Durable data (the imported PDFs, the edit projects, the signature images)
/// lives under the app documents directory. Anything regenerable (thumbnails,
/// staged export files) lives under the cache directory so Android is free to
/// reclaim it.
class AppPaths {
  AppPaths._(this.root, this.cacheRoot);

  /// `<appDocuments>/pdf_editor`
  final Directory root;

  /// `<appCache>/pdf_editor`
  final Directory cacheRoot;

  /// Points the app at explicit directories instead of the platform ones.
  ///
  /// Used by tests, which cannot reach `path_provider`'s platform channels, and
  /// available to any caller that wants storage somewhere else.
  AppPaths.at({required Directory root, required Directory cacheRoot})
    : this._(root, cacheRoot);

  static const _folderName = 'pdf_editor';

  /// Imported PDFs, kept byte-identical to what was imported.
  Directory get library => Directory(p.join(root.path, 'library'));

  /// One `<documentId>.json` edit project per document.
  Directory get projects => Directory(p.join(root.path, 'projects'));

  /// Transparent PNGs of the user's signatures and stamps.
  Directory get signatures => Directory(p.join(root.path, 'signatures'));

  /// Page thumbnails, keyed by document id and page number.
  Directory get thumbnails => Directory(p.join(cacheRoot.path, 'thumbnails'));

  /// Flattened PDFs staged for sharing or saving out.
  Directory get exports => Directory(p.join(cacheRoot.path, 'exports'));

  /// Short-lived working files.
  Directory get scratch => Directory(p.join(cacheRoot.path, 'scratch'));

  File get libraryIndex => File(p.join(root.path, 'library.json'));

  File get signatureIndex => File(p.join(root.path, 'signatures.json'));

  String libraryFile(String fileName) => p.join(library.path, fileName);

  String signatureFile(String fileName) => p.join(signatures.path, fileName);

  String thumbnailFile(String fileName) => p.join(thumbnails.path, fileName);

  String projectFile(String documentId) =>
      p.join(projects.path, '$documentId.json');

  List<Directory> get _all => [
    root,
    cacheRoot,
    library,
    projects,
    signatures,
    thumbnails,
    exports,
    scratch,
  ];

  static Future<AppPaths> resolve() async {
    final docs = await getApplicationDocumentsDirectory();
    final cache = await getApplicationCacheDirectory();
    final paths = AppPaths._(
      Directory(p.join(docs.path, _folderName)),
      Directory(p.join(cache.path, _folderName)),
    );
    await paths.ensureCreated();
    return paths;
  }

  Future<void> ensureCreated() async {
    for (final dir in _all) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    }
  }

  /// Drops everything regenerable. Safe to call at any time.
  Future<void> clearCaches() async {
    for (final dir in [thumbnails, exports, scratch]) {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
      await dir.create(recursive: true);
    }
  }
}

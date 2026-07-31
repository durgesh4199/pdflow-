import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../core/exceptions.dart';
import '../models/document_meta.dart';
import '../repositories/library_repository.dart';
import 'file_storage_service.dart';
import 'pdf_render_service.dart';
import 'thumbnail_service.dart';

/// Brings PDFs into the library.
///
/// Every import copies the file into the app's own storage. That costs disk but
/// buys correctness: content URIs handed over by Android's picker are temporary,
/// and the editor needs the same bytes to still be there next week.
class PdfImportService {
  const PdfImportService({
    required this.storage,
    required this.renderer,
    required this.thumbnails,
    required this.library,
  });

  final FileStorageService storage;
  final PdfRenderService renderer;
  final ThumbnailService thumbnails;
  final LibraryRepository library;

  /// Opens the system picker. Returns an empty list if the user backs out.
  Future<List<PlatformFile>> pickPdfFiles({bool allowMultiple = true}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      allowMultiple: allowMultiple,
    );
    return result?.files ?? const [];
  }

  /// Picks and imports in one step — the common "＋" button path.
  Future<List<DocumentMeta>> importFromPicker({
    bool allowMultiple = true,
    void Function(String fileName, Object error)? onError,
  }) async {
    final picked = await pickPdfFiles(allowMultiple: allowMultiple);
    final imported = <DocumentMeta>[];
    for (final file in picked) {
      final path = file.path;
      if (path == null) continue;
      try {
        imported.add(await importFile(path, title: _titleFrom(file.name)));
      } on Object catch (error) {
        // One bad file in a multi-select should not abort the rest.
        onError?.call(file.name, error);
      }
    }
    return imported;
  }

  /// Copies [sourcePath] into the library and registers it.
  ///
  /// Validation happens before the copy so a rejected file leaves nothing
  /// behind.
  Future<DocumentMeta> importFile(String sourcePath, {String? title}) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw NotFoundException('${p.basename(sourcePath)} could not be found.');
    }

    final geometry = await renderer.readGeometry(sourcePath);
    final originalName = p.basename(sourcePath);
    final resolvedTitle = title ?? _titleFrom(originalName);

    final stored = await storage.copyIntoLibrary(sourcePath, resolvedTitle);
    return _register(
      stored: stored,
      title: resolvedTitle,
      originalFileName: originalName,
      pageCount: geometry.pageCount,
    );
  }

  /// Registers PDF bytes the app produced itself — a merge result, a scan, or a
  /// flattened copy.
  Future<DocumentMeta> importBytes(
    Uint8List bytes, {
    required String title,
    String? originalFileName,
  }) async {
    final stored = await storage.writeIntoLibrary(bytes, title);
    try {
      final geometry = await renderer.readGeometry(stored.path);
      return _register(
        stored: stored,
        title: title,
        originalFileName: originalFileName,
        pageCount: geometry.pageCount,
      );
    } on Object {
      // Do not leave an unreferenced file behind if the bytes turn out bad.
      if (await stored.exists()) await stored.delete();
      rethrow;
    }
  }

  Future<DocumentMeta> _register({
    required File stored,
    required String title,
    required String? originalFileName,
    required int pageCount,
  }) async {
    final fileName = p.basename(stored.path);
    final now = DateTime.now();
    var meta = DocumentMeta(
      title: title,
      fileName: fileName,
      pageCount: pageCount,
      sizeBytes: await stored.length(),
      importedAt: now,
      updatedAt: now,
      originalFileName: originalFileName,
    );

    final cover = await thumbnails.thumbnail(meta.id, stored.path);
    if (cover != null) {
      meta = meta.copyWith(
        thumbnailFileName: p.basename(cover.path),
        updatedAt: now,
      );
    }

    await library.add(meta);
    return meta;
  }

  String _titleFrom(String fileName) {
    final stem = p.basenameWithoutExtension(fileName).trim();
    return stem.isEmpty ? 'Untitled' : stem;
  }
}

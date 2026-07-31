import 'dart:io';

import '../core/app_paths.dart';
import 'pdf_render_service.dart';

/// Disk cache of rendered page images.
///
/// Thumbnails live in the cache directory and are keyed by document id and page
/// number, so they are regenerated on demand and Android can evict them freely.
class ThumbnailService {
  const ThumbnailService(this.paths, this.renderer);

  final AppPaths paths;
  final PdfRenderService renderer;

  /// Size used for library cards.
  static const coverSize = 480;

  /// Size used for the page-manager grid.
  static const pageGridSize = 320;

  String fileNameFor(String documentId, int pageNumber, int size) =>
      '${documentId}_p${pageNumber}_$size.png';

  /// Returns the cached image, rendering it first if needed.
  Future<File?> thumbnail(
    String documentId,
    String pdfPath, {
    int pageNumber = 1,
    int size = coverSize,
    bool refresh = false,
  }) async {
    final target = File(
      paths.thumbnailFile(fileNameFor(documentId, pageNumber, size)),
    );
    if (!refresh && await target.exists()) return target;

    try {
      final png = await renderer.renderPageToPng(
        pdfPath,
        pageNumber,
        maxDimension: size,
      );
      if (!await paths.thumbnails.exists()) {
        await paths.thumbnails.create(recursive: true);
      }
      return await target.writeAsBytes(png, flush: true);
    } on Object {
      // A thumbnail is decoration: fall back to a placeholder in the UI rather
      // than surfacing an error for a document that otherwise opens fine.
      return null;
    }
  }

  /// Warms the cache for a run of pages, e.g. the visible part of a page grid.
  Future<Map<int, File>> thumbnails(
    String documentId,
    String pdfPath,
    Iterable<int> pageNumbers, {
    int size = pageGridSize,
  }) async {
    final missing = <int>[];
    final ready = <int, File>{};
    for (final pageNumber in pageNumbers) {
      final file = File(
        paths.thumbnailFile(fileNameFor(documentId, pageNumber, size)),
      );
      if (await file.exists()) {
        ready[pageNumber] = file;
      } else {
        missing.add(pageNumber);
      }
    }
    if (missing.isEmpty) return ready;

    try {
      final rendered = await renderer.renderPagesToPng(
        pdfPath,
        missing,
        maxDimension: size,
      );
      if (!await paths.thumbnails.exists()) {
        await paths.thumbnails.create(recursive: true);
      }
      for (final entry in rendered.entries) {
        final file = File(
          paths.thumbnailFile(fileNameFor(documentId, entry.key, size)),
        );
        ready[entry.key] = await file.writeAsBytes(entry.value, flush: true);
      }
    } on Object {
      // Partial results are still useful.
    }
    return ready;
  }
}

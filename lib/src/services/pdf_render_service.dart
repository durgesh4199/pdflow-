import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as pdfrx;

import '../core/exceptions.dart';

/// Rasterises PDF pages via pdfium (through `pdfrx`).
///
/// Used for thumbnails and the page-manager grid. The reading view does *not*
/// go through here — it uses `pdfrx`'s own `PdfViewer` widget, which keeps its
/// document open and manages tiling and caching itself.
class PdfRenderService {
  const PdfRenderService();

  /// Must be called once before any rendering. Idempotent.
  static Future<void> initialize() => pdfrx.pdfrxFlutterInitialize();

  /// Renders page [pageNumber] (1-based) as PNG bytes.
  ///
  /// The page is scaled so its longest side is [maxDimension] pixels, which
  /// keeps memory bounded regardless of how large the source page is.
  Future<Uint8List> renderPageToPng(
    String pdfPath,
    int pageNumber, {
    int maxDimension = 1600,
    String? password,
  }) async {
    final results = await renderPagesToPng(
      pdfPath,
      [pageNumber],
      maxDimension: maxDimension,
      password: password,
    );
    return results.values.first;
  }

  /// Renders several pages in a single open/close cycle.
  ///
  /// Keyed by page number so a caller that asked for pages 3, 7 and 9 does not
  /// have to track list positions.
  Future<Map<int, Uint8List>> renderPagesToPng(
    String pdfPath,
    Iterable<int> pageNumbers, {
    int maxDimension = 1600,
    String? password,
  }) async {
    await initialize();
    final document = await _open(pdfPath, password);
    try {
      final output = <int, Uint8List>{};
      for (final pageNumber in pageNumbers) {
        if (pageNumber < 1 || pageNumber > document.pages.length) continue;
        final page = document.pages[pageNumber - 1];
        final target = _fitWithin(
          Size(page.width, page.height),
          maxDimension.toDouble(),
        );
        final image = await page.render(
          fullWidth: target.width,
          fullHeight: target.height,
          backgroundColor: 0xffffffff,
        );
        if (image == null) {
          throw ExportException('Page $pageNumber could not be rendered.');
        }
        try {
          output[pageNumber] = await _encodeBgraToPng(
            image.pixels,
            image.width,
            image.height,
          );
        } finally {
          image.dispose();
        }
      }
      if (output.isEmpty) {
        throw const NotFoundException('No matching pages to render.');
      }
      return output;
    } finally {
      await document.dispose();
    }
  }

  /// Page count and visible page sizes in points.
  ///
  /// Cheaper than [renderPagesToPng] and enough to lay out a page grid before
  /// any pixels exist.
  Future<PdfPageGeometry> readGeometry(String pdfPath, {String? password}) async {
    await initialize();
    final document = await _open(pdfPath, password);
    try {
      return PdfPageGeometry([
        for (final page in document.pages) Size(page.width, page.height),
      ]);
    } finally {
      await document.dispose();
    }
  }

  Future<pdfrx.PdfDocument> _open(String path, String? password) async {
    try {
      return await pdfrx.PdfDocument.openFile(
        path,
        passwordProvider: password == null ? null : () => password,
      );
    } on pdfrx.PdfPasswordException {
      throw const PdfPasswordRequiredException();
    } on Object catch (error) {
      throw InvalidPdfException('Could not open the PDF.', error);
    }
  }
}

/// Visible page sizes in points, in page order.
class PdfPageGeometry {
  const PdfPageGeometry(this.pageSizes);

  final List<Size> pageSizes;

  int get pageCount => pageSizes.length;

  Size sizeOf(int pageNumber) => pageSizes[pageNumber - 1];

  double aspectRatioOf(int pageNumber) {
    final size = sizeOf(pageNumber);
    return size.height == 0 ? 1 : size.width / size.height;
  }
}

/// Scales [source] to fit a [maxDimension] box without upscaling past 1 pixel.
Size _fitWithin(Size source, double maxDimension) {
  final longest = math.max(source.width, source.height);
  if (longest <= 0) return const Size(1, 1);
  final scale = maxDimension / longest;
  return Size(
    math.max(source.width * scale, 1),
    math.max(source.height * scale, 1),
  );
}

/// pdfium hands back raw BGRA; PNG encoding is pure CPU work so it runs off the
/// UI isolate.
Future<Uint8List> _encodeBgraToPng(Uint8List pixels, int width, int height) {
  // Copied because the source buffer belongs to pdfium and is freed on dispose.
  final bytes = Uint8List.fromList(pixels);
  return Isolate.run(() {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: bytes.buffer,
      numChannels: 4,
      order: img.ChannelOrder.bgra,
    );
    return img.encodePng(image);
  });
}

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../core/exceptions.dart';
import '../models/annotation.dart';
import '../models/edit_project.dart';
import '../models/geometry.dart';
import '../models/page_edit.dart';

/// Turns an original PDF plus an edit project into finished PDF bytes.
///
/// This is the only place edits become permanent. It runs in a background
/// isolate because a large document can take seconds to rewrite, and
/// `syncfusion_flutter_pdf` is pure Dart so it needs no platform bindings.
///
/// The pipeline is deliberately two passes:
///
///  1. **Structure and rotation** — build a document whose pages are the pages
///     the user wants, in their order, each carrying its final `/Rotate`.
///  2. **Stamping** — reopen that result and draw the annotations. Because the
///     document is now *loaded*, Syncfusion applies each page's rotation to the
///     graphics canvas for us, so annotation coordinates can stay in the same
///     visible-page space the editor UI used.
///
/// Doing rotation before stamping is what keeps that coordinate story simple:
/// by the time annotations are drawn, "visible space" already means what the
/// user was looking at when they placed them.
class PdfCompositionService {
  const PdfCompositionService();

  /// Applies [project] to [sourceBytes] and returns the finished PDF.
  ///
  /// [signaturePaths] maps signature asset ids to PNG file paths, and
  /// [imagePaths] maps image annotation file names to paths. Both are read
  /// inside the isolate, so only the paths cross the boundary.
  Future<Uint8List> compose({
    required Uint8List sourceBytes,
    required PdfEditProject project,
    Map<String, String> signaturePaths = const {},
    Map<String, String> imagePaths = const {},
    String? title,
    String? author,
    List<int>? pageIndices,
  }) {
    final request = _CompositionRequest(
      sourceBytes: sourceBytes,
      projectJson: project.toJson(),
      signaturePaths: signaturePaths,
      imagePaths: imagePaths,
      title: title,
      author: author,
      pageIndices: pageIndices,
    );
    return Isolate.run(() => _composeSync(request));
  }

  /// Concatenates whole documents. Content is copied page by page as a
  /// template, which preserves the visual result but not form fields or
  /// bookmarks — acceptable for a merge, and the only option the Flutter PDF
  /// library offers.
  Future<Uint8List> merge(List<Uint8List> documents) {
    if (documents.isEmpty) {
      throw const ExportException('Nothing to merge.');
    }
    if (documents.length == 1) return Future.value(documents.first);
    return Isolate.run(() => _mergeSync(documents));
  }

  /// Extracts [pageIndices] (0-based, in the given order) into a new document.
  Future<Uint8List> extractPages(
    Uint8List sourceBytes,
    List<int> pageIndices,
  ) {
    if (pageIndices.isEmpty) {
      throw const ExportException('No pages selected.');
    }
    return Isolate.run(() => _extractSync(sourceBytes, pageIndices));
  }

  /// Reads the page count and page sizes without rendering anything.
  ///
  /// Cheaper than opening the document in the renderer, and used by the import
  /// path to validate a file before copying it into the library.
  Future<PdfStructure> readStructure(Uint8List sourceBytes) =>
      Isolate.run(() => _readStructureSync(sourceBytes));
}

/// Page geometry of an existing PDF, in points.
class PdfStructure {
  const PdfStructure({required this.pageSizes, required this.rotations});

  /// Visible size of each page, i.e. already swapped for 90°/270° rotation.
  final List<Size> pageSizes;

  /// Each page's own rotation in quarter turns.
  final List<int> rotations;

  int get pageCount => pageSizes.length;
}

// ---------------------------------------------------------------------------
// Isolate payloads and entry points. These must stay top-level so the closures
// handed to Isolate.run capture only plain data.
// ---------------------------------------------------------------------------

class _CompositionRequest {
  const _CompositionRequest({
    required this.sourceBytes,
    required this.projectJson,
    required this.signaturePaths,
    required this.imagePaths,
    required this.title,
    required this.author,
    required this.pageIndices,
  });

  final Uint8List sourceBytes;
  final Map<String, dynamic> projectJson;
  final Map<String, String> signaturePaths;
  final Map<String, String> imagePaths;
  final String? title;
  final String? author;

  /// Optional subset of *project* page indices to export.
  final List<int>? pageIndices;
}

/// How much rewriting the requested page structure needs.
enum _StructureMode {
  /// Same pages, same order — nothing to do.
  unchanged,

  /// Only removals, order preserved. Can be done in place, which keeps form
  /// fields, links and bookmarks intact.
  deletionsOnly,

  /// Reordering, duplication or inserted blanks — the document has to be
  /// rebuilt page by page.
  rebuild,
}

Uint8List _composeSync(_CompositionRequest request) {
  try {
    var project = PdfEditProject.fromJson(request.projectJson);

    final indices = request.pageIndices;
    if (indices != null) {
      final selected = <PageEdit>[
        for (final index in indices)
          if (index >= 0 && index < project.pages.length) project.pages[index],
      ];
      if (selected.isEmpty) {
        throw const ExportException('The selected page range is empty.');
      }
      project = project.copyWith(pages: selected);
    }

    if (project.pages.isEmpty) {
      throw const ExportException('A PDF must have at least one page.');
    }

    final structured = _applyStructureAndRotation(request.sourceBytes, project);
    return _applyAnnotations(structured, project, request);
  } on PdfEditorException {
    rethrow;
  } on Object catch (error) {
    throw ExportException('Could not build the PDF.', cause: error);
  }
}

/// Pass 1 — page selection, ordering and rotation.
Uint8List _applyStructureAndRotation(
  Uint8List sourceBytes,
  PdfEditProject project,
) {
  final document = PdfDocument(inputBytes: sourceBytes);
  try {
    final mode = _structureMode(project, document.pages.count);

    if (mode == _StructureMode.rebuild) {
      return _rebuildStructure(document, project);
    }

    if (mode == _StructureMode.deletionsOnly) {
      final kept = {for (final page in project.pages) page.sourceIndex};
      // Remove from the back so earlier indices stay valid.
      for (var index = document.pages.count - 1; index >= 0; index--) {
        if (!kept.contains(index)) {
          document.pages.removeAt(index);
        }
      }
    }

    // Rotation is absolute in the PDF, so add the user's turns to whatever the
    // page already declared.
    for (var index = 0; index < project.pages.length; index++) {
      final turns = project.pages[index].quarterTurns % 4;
      if (turns == 0) continue;
      final page = document.pages[index];
      final current = page.rotation.index;
      page.rotation = _rotationForTurns(current + turns);
    }

    return Uint8List.fromList(document.saveSync());
  } finally {
    document.dispose();
  }
}

Uint8List _rebuildStructure(PdfDocument source, PdfEditProject project) {
  final output = PdfDocument();
  try {
    // A rebuilt page is pure content: no implicit margins.
    output.pageSettings.setMargins(0);

    for (final pageEdit in project.pages) {
      if (pageEdit.isBlank) {
        _appendPage(
          output,
          pageEdit.blankSize ?? PageEdit.a4PortraitPoints,
          _rotationForTurns(pageEdit.quarterTurns),
        );
        continue;
      }

      final sourcePage = source.pages[pageEdit.sourceIndex];
      // createTemplate() hands back content in unrotated page space, and a
      // newly created page gets no rotation transform on its canvas, so the
      // template lands 1:1 and the final /Rotate is carried by the page dict.
      final template = sourcePage.createTemplate();
      final size = sourcePage.size;
      final page = _appendPage(
        output,
        size,
        _rotationForTurns(sourcePage.rotation.index + pageEdit.quarterTurns),
      );
      page.graphics.drawPdfTemplate(template, Offset.zero, size);
    }

    return Uint8List.fromList(output.saveSync());
  } finally {
    output.dispose();
  }
}

/// Appends a page of exactly [size] and [rotation] to a document being built.
///
/// One section per page, because page settings live on the section: a shared
/// section would force every page to the same size, which breaks merging
/// documents with mixed page geometry. `pages.insert` is not usable here — it
/// takes the loaded-document path and trips over an uninitialised page cache on
/// a document created from scratch.
PdfPage _appendPage(
  PdfDocument output,
  Size size,
  PdfPageRotateAngle rotation,
) {
  final section = output.sections!.add();
  section.pageSettings.size = size;
  section.pageSettings.orientation = _orientationFor(size);
  section.pageSettings.setMargins(0);
  section.pageSettings.rotate = rotation;
  return section.pages.add();
}

/// Pass 2 — draw the annotations onto the already-structured document.
Uint8List _applyAnnotations(
  Uint8List bytes,
  PdfEditProject project,
  _CompositionRequest request,
) {
  if (project.annotationCount == 0 &&
      request.title == null &&
      request.author == null) {
    return bytes;
  }

  final document = PdfDocument(inputBytes: bytes);
  try {
    if (request.title != null) {
      document.documentInformation.title = request.title!;
    }
    if (request.author != null) {
      document.documentInformation.author = request.author!;
    }

    final bitmaps = <String, PdfBitmap>{};

    for (var index = 0; index < project.pages.length; index++) {
      final pageEdit = project.pages[index];
      if (pageEdit.annotations.isEmpty) continue;
      if (index >= document.pages.count) break;

      final page = document.pages[index];
      final canvas = _visibleSize(page);
      for (final annotation in pageEdit.annotations) {
        _drawAnnotation(page.graphics, annotation, canvas, request, bitmaps);
      }
    }

    return Uint8List.fromList(document.saveSync());
  } finally {
    document.dispose();
  }
}

Uint8List _mergeSync(List<Uint8List> documents) {
  final output = PdfDocument();
  try {
    output.pageSettings.setMargins(0);
    for (final bytes in documents) {
      final source = PdfDocument(inputBytes: bytes);
      try {
        for (var index = 0; index < source.pages.count; index++) {
          final sourcePage = source.pages[index];
          final size = sourcePage.size;
          final page = _appendPage(output, size, sourcePage.rotation);
          page.graphics.drawPdfTemplate(
            sourcePage.createTemplate(),
            Offset.zero,
            size,
          );
        }
      } finally {
        source.dispose();
      }
    }
    return Uint8List.fromList(output.saveSync());
  } on Object catch (error) {
    throw ExportException('Could not merge the documents.', cause: error);
  } finally {
    output.dispose();
  }
}

Uint8List _extractSync(Uint8List sourceBytes, List<int> pageIndices) {
  final source = PdfDocument(inputBytes: sourceBytes);
  final output = PdfDocument();
  try {
    output.pageSettings.setMargins(0);
    for (final index in pageIndices) {
      if (index < 0 || index >= source.pages.count) continue;
      final sourcePage = source.pages[index];
      final size = sourcePage.size;
      final page = _appendPage(output, size, sourcePage.rotation);
      page.graphics.drawPdfTemplate(
        sourcePage.createTemplate(),
        Offset.zero,
        size,
      );
    }
    if (output.pages.count == 0) {
      throw const ExportException('None of the selected pages exist.');
    }
    return Uint8List.fromList(output.saveSync());
  } on PdfEditorException {
    rethrow;
  } on Object catch (error) {
    throw ExportException('Could not extract the pages.', cause: error);
  } finally {
    source.dispose();
    output.dispose();
  }
}

PdfStructure _readStructureSync(Uint8List sourceBytes) {
  final PdfDocument document;
  try {
    document = PdfDocument(inputBytes: sourceBytes);
  } on Object catch (error) {
    throw InvalidPdfException('This file could not be read as a PDF.', error);
  }
  try {
    final sizes = <Size>[];
    final rotations = <int>[];
    for (var index = 0; index < document.pages.count; index++) {
      final page = document.pages[index];
      sizes.add(_visibleSize(page));
      rotations.add(page.rotation.index);
    }
    if (sizes.isEmpty) {
      throw const InvalidPdfException('This PDF has no pages.');
    }
    return PdfStructure(pageSizes: sizes, rotations: rotations);
  } finally {
    document.dispose();
  }
}

// ---------------------------------------------------------------------------
// Drawing
// ---------------------------------------------------------------------------

void _drawAnnotation(
  PdfGraphics graphics,
  Annotation annotation,
  Size canvas,
  _CompositionRequest request,
  Map<String, PdfBitmap> bitmapCache,
) {
  final bounds = annotation.rect.toRect(canvas);
  if (bounds.width <= 0 || bounds.height <= 0) return;

  final state = graphics.save();
  try {
    if (annotation.opacity < 1) {
      graphics.setTransparency(annotation.opacity.clamp(0.0, 1.0));
    }

    // Rotate about the item's centre, then draw in a frame centred on origin.
    final Rect local;
    if (annotation.rotation % 360 != 0) {
      graphics.translateTransform(bounds.center.dx, bounds.center.dy);
      graphics.rotateTransform(annotation.rotation);
      local = Rect.fromLTWH(
        -bounds.width / 2,
        -bounds.height / 2,
        bounds.width,
        bounds.height,
      );
    } else {
      local = bounds;
    }

    switch (annotation) {
      case SignatureAnnotation():
        final bitmap = _loadBitmap(
          annotation.assetId,
          request.signaturePaths[annotation.assetId],
          bitmapCache,
        );
        if (bitmap != null) graphics.drawImage(bitmap, local);
      case ImageAnnotation():
        final bitmap = _loadBitmap(
          annotation.fileName,
          request.imagePaths[annotation.fileName],
          bitmapCache,
        );
        if (bitmap != null) graphics.drawImage(bitmap, local);
      case HighlightAnnotation():
        graphics.drawRectangle(
          brush: PdfSolidBrush(_toPdfColor(annotation.colorArgb)),
          bounds: local,
        );
      case TextAnnotation():
        _drawText(graphics, annotation, local);
      case InkAnnotation():
        _drawInk(graphics, annotation, local);
      case ShapeAnnotation():
        _drawShape(graphics, annotation, local);
    }
  } finally {
    graphics.restore(state);
  }
}

void _drawText(PdfGraphics graphics, TextAnnotation annotation, Rect bounds) {
  if (annotation.text.isEmpty) return;

  final styles = <PdfFontStyle>[
    if (annotation.bold) PdfFontStyle.bold,
    if (annotation.italic) PdfFontStyle.italic,
    if (annotation.underline) PdfFontStyle.underline,
  ];
  final font = PdfStandardFont(
    switch (annotation.fontFamily) {
      PdfFontFamilyOption.helvetica => PdfFontFamily.helvetica,
      PdfFontFamilyOption.timesRoman => PdfFontFamily.timesRoman,
      PdfFontFamilyOption.courier => PdfFontFamily.courier,
    },
    math.max(annotation.fontSizePt, 1),
    multiStyle: styles.isEmpty ? null : styles,
  );

  graphics.drawString(
    annotation.text,
    font,
    brush: PdfSolidBrush(_toPdfColor(annotation.colorArgb)),
    bounds: bounds,
    format: PdfStringFormat(
      alignment: switch (annotation.align) {
        TextBoxAlign.left => PdfTextAlignment.left,
        TextBoxAlign.center => PdfTextAlignment.center,
        TextBoxAlign.right => PdfTextAlignment.right,
      },
      lineAlignment: PdfVerticalAlignment.top,
      wordWrap: PdfWordWrapType.word,
    ),
  );
}

void _drawInk(PdfGraphics graphics, InkAnnotation annotation, Rect bounds) {
  final pen = PdfPen(
    _toPdfColor(annotation.colorArgb),
    width: math.max(annotation.strokeWidthPt, 0.1),
  )
    ..lineCap = PdfLineCap.round
    ..lineJoin = PdfLineJoin.round;

  for (final stroke in annotation.strokes) {
    if (stroke.length < 2) {
      // A single tap: a dot the width of the pen.
      if (stroke.length == 1) {
        final point = _localPoint(stroke.first, bounds);
        final radius = math.max(annotation.strokeWidthPt, 0.5) / 2;
        graphics.drawEllipse(
          Rect.fromCircle(center: point, radius: radius),
          brush: PdfSolidBrush(_toPdfColor(annotation.colorArgb)),
        );
      }
      continue;
    }
    // addPath wants a point type per point: 0 starts a subpath, 1 continues it
    // with a straight segment.
    final points = [for (final point in stroke) _localPoint(point, bounds)];
    final path = PdfPath()
      ..addPath(points, [0, for (var i = 1; i < points.length; i++) 1]);
    graphics.drawPath(path, pen: pen);
  }
}

void _drawShape(PdfGraphics graphics, ShapeAnnotation annotation, Rect bounds) {
  final pen = PdfPen(
    _toPdfColor(annotation.strokeArgb),
    width: math.max(annotation.strokeWidthPt, 0.1),
  )..lineCap = PdfLineCap.round;
  final brush = annotation.fillArgb == null
      ? null
      : PdfSolidBrush(_toPdfColor(annotation.fillArgb!));

  switch (annotation.shape) {
    case ShapeKind.rectangle:
      graphics.drawRectangle(pen: pen, brush: brush, bounds: bounds);
    case ShapeKind.ellipse:
      graphics.drawEllipse(bounds, pen: pen, brush: brush);
    case ShapeKind.line:
      graphics.drawLine(pen, bounds.topLeft, bounds.bottomRight);
    case ShapeKind.arrow:
      graphics.drawLine(pen, bounds.topLeft, bounds.bottomRight);
      _drawArrowHead(graphics, pen, bounds.topLeft, bounds.bottomRight);
  }
}

void _drawArrowHead(
  PdfGraphics graphics,
  PdfPen pen,
  Offset from,
  Offset to,
) {
  final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
  final length = math.max((to - from).distance * 0.18, pen.width * 3);
  const spread = 0.42; // ~24°
  for (final side in [-1, 1]) {
    final theta = angle + math.pi + side * spread;
    graphics.drawLine(
      pen,
      to,
      Offset(to.dx + length * math.cos(theta), to.dy + length * math.sin(theta)),
    );
  }
}

Offset _localPoint(NormPoint point, Rect bounds) =>
    Offset(bounds.left + point.x * bounds.width, bounds.top + point.y * bounds.height);

PdfBitmap? _loadBitmap(
  String cacheKey,
  String? path,
  Map<String, PdfBitmap> cache,
) {
  if (path == null) return null;
  final cached = cache[cacheKey];
  if (cached != null) return cached;
  try {
    // Read inside the isolate so large PNGs never cross the message boundary.
    final bytes = File(path).readAsBytesSync();
    final bitmap = PdfBitmap(bytes);
    cache[cacheKey] = bitmap;
    return bitmap;
  } on Object {
    // A missing or unreadable stamp should not sink the whole export.
    return null;
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

_StructureMode _structureMode(PdfEditProject project, int originalPageCount) {
  if (!project.structureDiffersFrom(originalPageCount)) {
    return _StructureMode.unchanged;
  }
  var previous = -1;
  for (final page in project.pages) {
    if (page.isBlank) return _StructureMode.rebuild;
    if (page.sourceIndex <= previous) return _StructureMode.rebuild;
    if (page.sourceIndex >= originalPageCount) return _StructureMode.rebuild;
    previous = page.sourceIndex;
  }
  return _StructureMode.deletionsOnly;
}

/// The page box as the user sees it: width and height swap for quarter turns.
Size _visibleSize(PdfPage page) {
  final size = page.size;
  final rotation = page.rotation;
  final swapped =
      rotation == PdfPageRotateAngle.rotateAngle90 ||
      rotation == PdfPageRotateAngle.rotateAngle270;
  return swapped ? Size(size.height, size.width) : size;
}

PdfPageRotateAngle _rotationForTurns(int turns) =>
    PdfPageRotateAngle.values[((turns % 4) + 4) % 4];

PdfPageOrientation _orientationFor(Size size) => size.width > size.height
    ? PdfPageOrientation.landscape
    : PdfPageOrientation.portrait;

PdfColor _toPdfColor(int argb) => PdfColor(
  (argb >> 16) & 0xff,
  (argb >> 8) & 0xff,
  argb & 0xff,
  (argb >> 24) & 0xff,
);

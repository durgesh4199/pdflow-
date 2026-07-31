import '../core/ids.dart';
import '../core/json_store.dart';
import 'geometry.dart';

/// Discriminator persisted in JSON. Renaming a value breaks saved projects, so
/// add new kinds rather than repurposing old ones.
enum AnnotationKind { signature, image, text, ink, shape, highlight }

enum ShapeKind { rectangle, ellipse, line, arrow }

enum TextBoxAlign { left, center, right }

/// One editable item placed on a page.
///
/// Annotations are never burnt into the PDF while editing — they live in the
/// project file and are stamped only on export, which is what makes every edit
/// undoable and re-editable later.
sealed class Annotation {
  const Annotation({
    required this.id,
    required this.rect,
    this.rotation = 0,
    this.opacity = 1,
    this.locked = false,
  });

  final String id;

  /// Placement on the page, normalized against the page's *visible* box (i.e.
  /// after the page's own rotation is applied).
  final NormRect rect;

  /// Clockwise degrees, applied around the centre of [rect].
  final double rotation;

  final double opacity;

  /// Locked items are drawn but ignored by hit-testing.
  final bool locked;

  AnnotationKind get kind;

  Annotation copyWithRect(NormRect rect);

  Annotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
  });

  Map<String, dynamic> toJson();

  /// Fields shared by every kind.
  Map<String, dynamic> get _baseJson => {
    'id': id,
    'kind': kind.name,
    'rect': rect.toJson(),
    'rotation': rotation,
    'opacity': opacity,
    'locked': locked,
  };

  static Annotation fromJson(Map<String, dynamic> json) {
    final kind = json.enumByName(
      'kind',
      AnnotationKind.values,
      AnnotationKind.shape,
    );
    return switch (kind) {
      AnnotationKind.signature => SignatureAnnotation.fromJson(json),
      AnnotationKind.image => ImageAnnotation.fromJson(json),
      AnnotationKind.text => TextAnnotation.fromJson(json),
      AnnotationKind.ink => InkAnnotation.fromJson(json),
      AnnotationKind.shape => ShapeAnnotation.fromJson(json),
      AnnotationKind.highlight => HighlightAnnotation.fromJson(json),
    };
  }
}

/// A saved signature stamped onto the page. [assetId] refers to a
/// `SignatureAsset` in the signature library, so the same signature reused
/// across documents stays a single file on disk.
class SignatureAnnotation extends Annotation {
  SignatureAnnotation({
    String? id,
    required this.assetId,
    required super.rect,
    super.rotation,
    super.opacity,
    super.locked,
  }) : super(id: id ?? newId());

  factory SignatureAnnotation.fromJson(Map<String, dynamic> json) =>
      SignatureAnnotation(
        id: json.str('id', newId()),
        assetId: json.str('assetId'),
        rect: NormRect.fromJson(json['rect'] as Map<String, dynamic>? ?? {}),
        rotation: json.real('rotation'),
        opacity: json.real('opacity', 1),
        locked: json.boolean('locked'),
      );

  final String assetId;

  @override
  AnnotationKind get kind => AnnotationKind.signature;

  @override
  SignatureAnnotation copyWithRect(NormRect rect) =>
      copyWithTransform(rect: rect);

  @override
  SignatureAnnotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    String? assetId,
  }) => SignatureAnnotation(
    id: id,
    assetId: assetId ?? this.assetId,
    rect: rect ?? this.rect,
    rotation: rotation ?? this.rotation,
    opacity: opacity ?? this.opacity,
    locked: locked ?? this.locked,
  );

  @override
  Map<String, dynamic> toJson() => {..._baseJson, 'assetId': assetId};
}

/// An arbitrary picture (photo, logo, scanned stamp) placed on the page.
///
/// Unlike [SignatureAnnotation] the bytes belong to this document alone and are
/// stored next to the project as [fileName] inside the signatures directory.
class ImageAnnotation extends Annotation {
  ImageAnnotation({
    String? id,
    required this.fileName,
    required super.rect,
    super.rotation,
    super.opacity,
    super.locked,
  }) : super(id: id ?? newId());

  factory ImageAnnotation.fromJson(Map<String, dynamic> json) => ImageAnnotation(
    id: json.str('id', newId()),
    fileName: json.str('fileName'),
    rect: NormRect.fromJson(json['rect'] as Map<String, dynamic>? ?? {}),
    rotation: json.real('rotation'),
    opacity: json.real('opacity', 1),
    locked: json.boolean('locked'),
  );

  final String fileName;

  @override
  AnnotationKind get kind => AnnotationKind.image;

  @override
  ImageAnnotation copyWithRect(NormRect rect) => copyWithTransform(rect: rect);

  @override
  ImageAnnotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    String? fileName,
  }) => ImageAnnotation(
    id: id,
    fileName: fileName ?? this.fileName,
    rect: rect ?? this.rect,
    rotation: rotation ?? this.rotation,
    opacity: opacity ?? this.opacity,
    locked: locked ?? this.locked,
  );

  @override
  Map<String, dynamic> toJson() => {..._baseJson, 'fileName': fileName};
}

/// A text box. [fontSizePt] is in PDF points rather than normalized units so
/// text keeps a predictable physical size and matches what the export produces.
class TextAnnotation extends Annotation {
  TextAnnotation({
    String? id,
    required this.text,
    required super.rect,
    this.fontSizePt = 14,
    this.colorArgb = 0xff000000,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.align = TextBoxAlign.left,
    this.fontFamily = PdfFontFamilyOption.helvetica,
    super.rotation,
    super.opacity,
    super.locked,
  }) : super(id: id ?? newId());

  factory TextAnnotation.fromJson(Map<String, dynamic> json) => TextAnnotation(
    id: json.str('id', newId()),
    text: json.str('text'),
    rect: NormRect.fromJson(json['rect'] as Map<String, dynamic>? ?? {}),
    fontSizePt: json.real('fontSizePt', 14),
    colorArgb: json.integer('colorArgb', 0xff000000),
    bold: json.boolean('bold'),
    italic: json.boolean('italic'),
    underline: json.boolean('underline'),
    align: json.enumByName('align', TextBoxAlign.values, TextBoxAlign.left),
    fontFamily: json.enumByName(
      'fontFamily',
      PdfFontFamilyOption.values,
      PdfFontFamilyOption.helvetica,
    ),
    rotation: json.real('rotation'),
    opacity: json.real('opacity', 1),
    locked: json.boolean('locked'),
  );

  final String text;
  final double fontSizePt;
  final int colorArgb;
  final bool bold;
  final bool italic;
  final bool underline;
  final TextBoxAlign align;
  final PdfFontFamilyOption fontFamily;

  @override
  AnnotationKind get kind => AnnotationKind.text;

  @override
  TextAnnotation copyWithRect(NormRect rect) => copyWithTransform(rect: rect);

  @override
  TextAnnotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    String? text,
    double? fontSizePt,
    int? colorArgb,
    bool? bold,
    bool? italic,
    bool? underline,
    TextBoxAlign? align,
    PdfFontFamilyOption? fontFamily,
  }) => TextAnnotation(
    id: id,
    text: text ?? this.text,
    rect: rect ?? this.rect,
    fontSizePt: fontSizePt ?? this.fontSizePt,
    colorArgb: colorArgb ?? this.colorArgb,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    align: align ?? this.align,
    fontFamily: fontFamily ?? this.fontFamily,
    rotation: rotation ?? this.rotation,
    opacity: opacity ?? this.opacity,
    locked: locked ?? this.locked,
  );

  @override
  Map<String, dynamic> toJson() => {
    ..._baseJson,
    'text': text,
    'fontSizePt': fontSizePt,
    'colorArgb': colorArgb,
    'bold': bold,
    'italic': italic,
    'underline': underline,
    'align': align.name,
    'fontFamily': fontFamily.name,
  };
}

/// The 14 PDF standard fonts need no embedded font files, which keeps exports
/// small and avoids bundling font assets.
enum PdfFontFamilyOption { helvetica, timesRoman, courier }

/// Freehand drawing. Strokes are stored in the annotation's *local* space
/// (0..1 within [rect]) so moving or resizing the drawing is a rect edit only.
class InkAnnotation extends Annotation {
  InkAnnotation({
    String? id,
    required this.strokes,
    required super.rect,
    this.colorArgb = 0xff1a73e8,
    this.strokeWidthPt = 2,
    super.rotation,
    super.opacity,
    super.locked,
  }) : super(id: id ?? newId());

  factory InkAnnotation.fromJson(Map<String, dynamic> json) {
    final rawStrokes = json['strokes'];
    final strokes = <List<NormPoint>>[];
    if (rawStrokes is List) {
      for (final stroke in rawStrokes) {
        if (stroke is! List) continue;
        strokes.add([
          for (final point in stroke.whereType<Map<String, dynamic>>())
            NormPoint.fromJson(point),
        ]);
      }
    }
    return InkAnnotation(
      id: json.str('id', newId()),
      strokes: strokes,
      rect: NormRect.fromJson(json['rect'] as Map<String, dynamic>? ?? {}),
      colorArgb: json.integer('colorArgb', 0xff1a73e8),
      strokeWidthPt: json.real('strokeWidthPt', 2),
      rotation: json.real('rotation'),
      opacity: json.real('opacity', 1),
      locked: json.boolean('locked'),
    );
  }

  /// Builds an ink annotation from points captured in page space.
  factory InkAnnotation.fromPageStrokes(
    List<List<NormPoint>> pageStrokes, {
    int colorArgb = 0xff1a73e8,
    double strokeWidthPt = 2,
    double opacity = 1,
  }) {
    final bounds = boundsOf(pageStrokes.expand((stroke) => stroke));
    return InkAnnotation(
      strokes: [
        for (final stroke in pageStrokes) toLocalSpace(stroke, bounds),
      ],
      rect: bounds,
      colorArgb: colorArgb,
      strokeWidthPt: strokeWidthPt,
      opacity: opacity,
    );
  }

  final List<List<NormPoint>> strokes;
  final int colorArgb;
  final double strokeWidthPt;

  /// Strokes projected back onto the page, for painting and for export.
  List<List<NormPoint>> get pageStrokes => [
    for (final stroke in strokes) toPageSpace(stroke, rect),
  ];

  @override
  AnnotationKind get kind => AnnotationKind.ink;

  @override
  InkAnnotation copyWithRect(NormRect rect) => copyWithTransform(rect: rect);

  @override
  InkAnnotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    List<List<NormPoint>>? strokes,
    int? colorArgb,
    double? strokeWidthPt,
  }) => InkAnnotation(
    id: id,
    strokes: strokes ?? this.strokes,
    rect: rect ?? this.rect,
    colorArgb: colorArgb ?? this.colorArgb,
    strokeWidthPt: strokeWidthPt ?? this.strokeWidthPt,
    rotation: rotation ?? this.rotation,
    opacity: opacity ?? this.opacity,
    locked: locked ?? this.locked,
  );

  @override
  Map<String, dynamic> toJson() => {
    ..._baseJson,
    'strokes': [
      for (final stroke in strokes)
        [for (final point in stroke) point.toJson()],
    ],
    'colorArgb': colorArgb,
    'strokeWidthPt': strokeWidthPt,
  };
}

/// Rectangle, ellipse, line or arrow. A filled white rectangle doubles as the
/// whiteout tool; a filled black one as a redaction.
class ShapeAnnotation extends Annotation {
  ShapeAnnotation({
    String? id,
    required this.shape,
    required super.rect,
    this.strokeArgb = 0xff1a73e8,
    this.fillArgb,
    this.strokeWidthPt = 2,
    super.rotation,
    super.opacity,
    super.locked,
  }) : super(id: id ?? newId());

  factory ShapeAnnotation.fromJson(Map<String, dynamic> json) =>
      ShapeAnnotation(
        id: json.str('id', newId()),
        shape: json.enumByName('shape', ShapeKind.values, ShapeKind.rectangle),
        rect: NormRect.fromJson(json['rect'] as Map<String, dynamic>? ?? {}),
        strokeArgb: json.integer('strokeArgb', 0xff1a73e8),
        fillArgb: json['fillArgb'] is int ? json['fillArgb'] as int : null,
        strokeWidthPt: json.real('strokeWidthPt', 2),
        rotation: json.real('rotation'),
        opacity: json.real('opacity', 1),
        locked: json.boolean('locked'),
      );

  final ShapeKind shape;
  final int strokeArgb;

  /// Null means "outline only".
  final int? fillArgb;
  final double strokeWidthPt;

  @override
  AnnotationKind get kind => AnnotationKind.shape;

  @override
  ShapeAnnotation copyWithRect(NormRect rect) => copyWithTransform(rect: rect);

  @override
  ShapeAnnotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    ShapeKind? shape,
    int? strokeArgb,
    int? fillArgb,
    bool clearFill = false,
    double? strokeWidthPt,
  }) => ShapeAnnotation(
    id: id,
    shape: shape ?? this.shape,
    rect: rect ?? this.rect,
    strokeArgb: strokeArgb ?? this.strokeArgb,
    fillArgb: clearFill ? null : (fillArgb ?? this.fillArgb),
    strokeWidthPt: strokeWidthPt ?? this.strokeWidthPt,
    rotation: rotation ?? this.rotation,
    opacity: opacity ?? this.opacity,
    locked: locked ?? this.locked,
  );

  @override
  Map<String, dynamic> toJson() => {
    ..._baseJson,
    'shape': shape.name,
    'strokeArgb': strokeArgb,
    if (fillArgb != null) 'fillArgb': fillArgb,
    'strokeWidthPt': strokeWidthPt,
  };
}

/// A translucent colour band over existing content. Kept separate from
/// [ShapeAnnotation] because it defaults to multiply-style low opacity and has
/// no stroke.
class HighlightAnnotation extends Annotation {
  HighlightAnnotation({
    String? id,
    required super.rect,
    this.colorArgb = 0xffffeb3b,
    super.rotation,
    super.opacity = 0.35,
    super.locked,
  }) : super(id: id ?? newId());

  factory HighlightAnnotation.fromJson(Map<String, dynamic> json) =>
      HighlightAnnotation(
        id: json.str('id', newId()),
        rect: NormRect.fromJson(json['rect'] as Map<String, dynamic>? ?? {}),
        colorArgb: json.integer('colorArgb', 0xffffeb3b),
        rotation: json.real('rotation'),
        opacity: json.real('opacity', 0.35),
        locked: json.boolean('locked'),
      );

  final int colorArgb;

  @override
  AnnotationKind get kind => AnnotationKind.highlight;

  @override
  HighlightAnnotation copyWithRect(NormRect rect) =>
      copyWithTransform(rect: rect);

  @override
  HighlightAnnotation copyWithTransform({
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    int? colorArgb,
  }) => HighlightAnnotation(
    id: id,
    rect: rect ?? this.rect,
    colorArgb: colorArgb ?? this.colorArgb,
    rotation: rotation ?? this.rotation,
    opacity: opacity ?? this.opacity,
    locked: locked ?? this.locked,
  );

  @override
  Map<String, dynamic> toJson() => {..._baseJson, 'colorArgb': colorArgb};
}

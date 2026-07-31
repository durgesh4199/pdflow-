import 'annotation.dart';

/// The two top-level states of the document screen.
///
/// Viewer mode is read-only and gets the fast scroll/zoom path; editor mode
/// enables hit-testing, selection handles and the tool bar. The same open
/// document backs both, so switching is instant and never reloads the PDF.
enum EditorMode { viewer, editor }

extension EditorModeX on EditorMode {
  bool get isEditing => this == EditorMode.editor;

  EditorMode get toggled =>
      this == EditorMode.viewer ? EditorMode.editor : EditorMode.viewer;
}

/// What a tap on the page does while in editor mode.
enum EditorTool {
  /// Select, move and resize existing items.
  select,

  /// Tap to drop the active signature.
  signature,

  /// Tap to place a picture.
  image,

  /// Tap to create a text box.
  text,

  /// Drag to draw freehand.
  draw,

  /// Drag to lay down a translucent band.
  highlight,

  /// Drag to draw a rectangle, ellipse, line or arrow.
  shape,

  /// Tap an item to delete it.
  eraser,
}

extension EditorToolX on EditorTool {
  /// Tools that create their item from a drag gesture rather than a tap.
  bool get isDragToCreate =>
      this == EditorTool.draw ||
      this == EditorTool.highlight ||
      this == EditorTool.shape;
}

/// Current tool settings — the state behind the colour swatches, thickness
/// slider and font controls. Kept as one immutable value so the toolbar can be
/// rebuilt from a single watch.
class ToolSettings {
  // Defaults are drawn from the design system's ink palette, so the tray always
  // opens with one of its own swatches lit rather than an off-system colour.
  const ToolSettings({
    this.inkColorArgb = 0xff8ec9f5,
    this.strokeWidthPt = 2,
    this.highlightColorArgb = 0xfff5d76e,
    this.highlightOpacity = 0.35,
    this.shape = ShapeKind.rectangle,
    this.shapeFillArgb,
    this.textColorArgb = 0xffe9e9ed,
    this.fontSizePt = 14,
    this.fontFamily = PdfFontFamilyOption.helvetica,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.textAlign = TextBoxAlign.left,
  });

  final int inkColorArgb;
  final double strokeWidthPt;
  final int highlightColorArgb;
  final double highlightOpacity;
  final ShapeKind shape;
  final int? shapeFillArgb;
  final int textColorArgb;
  final double fontSizePt;
  final PdfFontFamilyOption fontFamily;
  final bool bold;
  final bool italic;
  final bool underline;
  final TextBoxAlign textAlign;

  ToolSettings copyWith({
    int? inkColorArgb,
    double? strokeWidthPt,
    int? highlightColorArgb,
    double? highlightOpacity,
    ShapeKind? shape,
    int? shapeFillArgb,
    bool clearShapeFill = false,
    int? textColorArgb,
    double? fontSizePt,
    PdfFontFamilyOption? fontFamily,
    bool? bold,
    bool? italic,
    bool? underline,
    TextBoxAlign? textAlign,
  }) => ToolSettings(
    inkColorArgb: inkColorArgb ?? this.inkColorArgb,
    strokeWidthPt: strokeWidthPt ?? this.strokeWidthPt,
    highlightColorArgb: highlightColorArgb ?? this.highlightColorArgb,
    highlightOpacity: highlightOpacity ?? this.highlightOpacity,
    shape: shape ?? this.shape,
    shapeFillArgb: clearShapeFill ? null : (shapeFillArgb ?? this.shapeFillArgb),
    textColorArgb: textColorArgb ?? this.textColorArgb,
    fontSizePt: fontSizePt ?? this.fontSizePt,
    fontFamily: fontFamily ?? this.fontFamily,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    textAlign: textAlign ?? this.textAlign,
  );
}

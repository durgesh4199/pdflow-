import 'dart:ui';

import '../models/annotation.dart';
import '../models/document_meta.dart';
import '../models/edit_project.dart';
import '../models/editor_mode.dart';
import '../models/page_edit.dart';

/// Everything the document screen needs to render, in one immutable value.
///
/// Both viewer and editor mode read from this, which is what makes switching
/// between them instant — no reload, no state migration, just a flag.
class EditorState {
  const EditorState({
    required this.document,
    required this.project,
    required this.pdfPath,
    required this.sourcePageSizes,
    this.mode = EditorMode.viewer,
    this.tool = EditorTool.select,
    this.toolSettings = const ToolSettings(),
    this.currentPageIndex = 0,
    this.selectedAnnotationId,
    this.activeSignatureId,
    this.hasUnsavedChanges = false,
    this.isSaving = false,
    this.isExporting = false,
    this.undoDepth = 0,
    this.redoDepth = 0,
  });

  final DocumentMeta document;

  /// The current edit stack. Never written to the PDF until export.
  final PdfEditProject project;

  /// Absolute path of the stored original PDF, for the viewer widget.
  final String pdfPath;

  /// Visible size in points of each page of the *original* file, indexed by
  /// source page index.
  final List<Size> sourcePageSizes;

  final EditorMode mode;
  final EditorTool tool;
  final ToolSettings toolSettings;

  /// Index into `project.pages`, not into the original document.
  final int currentPageIndex;

  final String? selectedAnnotationId;

  /// Signature the signature tool will stamp on the next tap.
  final String? activeSignatureId;

  final bool hasUnsavedChanges;
  final bool isSaving;
  final bool isExporting;
  final int undoDepth;
  final int redoDepth;

  bool get canUndo => undoDepth > 0;
  bool get canRedo => redoDepth > 0;
  bool get isEditing => mode.isEditing;
  int get pageCount => project.pageCount;

  PageEdit? get currentPage => project.pageAt(currentPageIndex);

  Annotation? get selectedAnnotation {
    final id = selectedAnnotationId;
    if (id == null) return null;
    return project.locateAnnotation(id)?.annotation;
  }

  /// The page box as the user sees it, in points.
  ///
  /// Annotation coordinates are normalized against exactly this box, so the UI
  /// and the export agree on where things go.
  Size visiblePageSize(int pageIndex) {
    final page = project.pageAt(pageIndex);
    if (page == null) return PageEdit.a4PortraitPoints;
    final base = page.isBlank
        ? (page.blankSize ?? PageEdit.a4PortraitPoints)
        : (page.sourceIndex >= 0 && page.sourceIndex < sourcePageSizes.length
              ? sourcePageSizes[page.sourceIndex]
              : PageEdit.a4PortraitPoints);
    return page.quarterTurns.isOdd
        ? Size(base.height, base.width)
        : base;
  }

  double pageAspectRatio(int pageIndex) {
    final size = visiblePageSize(pageIndex);
    return size.height == 0 ? 1 : size.width / size.height;
  }

  EditorState copyWith({
    DocumentMeta? document,
    PdfEditProject? project,
    String? pdfPath,
    List<Size>? sourcePageSizes,
    EditorMode? mode,
    EditorTool? tool,
    ToolSettings? toolSettings,
    int? currentPageIndex,
    String? selectedAnnotationId,
    bool clearSelection = false,
    String? activeSignatureId,
    bool? hasUnsavedChanges,
    bool? isSaving,
    bool? isExporting,
    int? undoDepth,
    int? redoDepth,
  }) => EditorState(
    document: document ?? this.document,
    project: project ?? this.project,
    pdfPath: pdfPath ?? this.pdfPath,
    sourcePageSizes: sourcePageSizes ?? this.sourcePageSizes,
    mode: mode ?? this.mode,
    tool: tool ?? this.tool,
    toolSettings: toolSettings ?? this.toolSettings,
    currentPageIndex: currentPageIndex ?? this.currentPageIndex,
    selectedAnnotationId: clearSelection
        ? null
        : (selectedAnnotationId ?? this.selectedAnnotationId),
    activeSignatureId: activeSignatureId ?? this.activeSignatureId,
    hasUnsavedChanges: hasUnsavedChanges ?? this.hasUnsavedChanges,
    isSaving: isSaving ?? this.isSaving,
    isExporting: isExporting ?? this.isExporting,
    undoDepth: undoDepth ?? this.undoDepth,
    redoDepth: redoDepth ?? this.redoDepth,
  );
}

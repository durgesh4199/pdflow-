import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/exceptions.dart';
import '../models/annotation.dart';
import '../models/edit_project.dart';
import '../models/editor_mode.dart';
import '../models/export_options.dart';
import '../models/geometry.dart';
import '../models/signature_asset.dart';
import '../services/pdf_export_service.dart';
import 'editor_state.dart';
import 'providers.dart';

/// Drives the open document: mode switching, tools, edits, undo and export.
///
/// One document is open at a time, so this is a single provider rather than a
/// family — [open] swaps documents and [close] tears down.
///
/// Every mutation goes through [_apply], which is what keeps undo, autosave and
/// the dirty flag consistent no matter which entry point the UI used.
class EditorController extends AsyncNotifier<EditorState?> {
  static const _maxUndoSteps = 60;
  static const _autosaveDelay = Duration(milliseconds: 700);

  final List<PdfEditProject> _undoStack = [];
  final List<PdfEditProject> _redoStack = [];
  Timer? _autosaveTimer;

  @override
  FutureOr<EditorState?> build() {
    ref.onDispose(() => _autosaveTimer?.cancel());
    return null;
  }

  EditorState? get _current => state.value;

  // -- Lifecycle -----------------------------------------------------------

  /// Loads a document and its saved edits.
  Future<void> open(String documentId, {EditorMode mode = EditorMode.viewer}) async {
    _autosaveTimer?.cancel();
    _undoStack.clear();
    _redoStack.clear();
    state = const AsyncValue.loading();

    state = await AsyncValue.guard(() async {
      final library = ref.read(libraryRepositoryProvider);
      final storage = ref.read(fileStorageProvider);
      final renderer = ref.read(pdfRenderProvider);
      final projects = ref.read(projectRepositoryProvider);

      final document = await library.requireById(documentId);
      final file = storage.libraryFile(document.fileName);
      if (!await file.exists()) {
        throw NotFoundException(
          'The file for "${document.title}" is missing. It may have been removed.',
        );
      }

      final geometry = await renderer.readGeometry(file.path);
      final project = await projects.load(documentId, geometry.pageCount);

      return EditorState(
        document: document,
        project: project,
        pdfPath: file.path,
        sourcePageSizes: geometry.pageSizes,
        mode: mode,
        activeSignatureId:
            (await ref.read(signatureRepositoryProvider).preferred())?.id,
      );
    });
  }

  /// Flushes pending edits and clears the open document.
  Future<void> close({bool save = true}) async {
    _autosaveTimer?.cancel();
    if (save) await saveNow();
    _undoStack.clear();
    _redoStack.clear();
    state = const AsyncValue.data(null);
  }

  /// Re-reads the document from disk, e.g. after edits were flattened onto it.
  Future<void> reload() async {
    final documentId = _current?.document.id;
    if (documentId == null) return;
    await open(documentId, mode: _current?.mode ?? EditorMode.viewer);
  }

  // -- Mode, tools and selection ------------------------------------------

  void setMode(EditorMode mode) {
    final current = _current;
    if (current == null || current.mode == mode) return;
    // Leaving the editor drops the selection so handles do not linger over the
    // read-only view.
    state = AsyncValue.data(
      mode.isEditing
          ? current.copyWith(mode: mode)
          : current.copyWith(
              mode: mode,
              tool: EditorTool.select,
              clearSelection: true,
            ),
    );
  }

  void toggleMode() {
    final current = _current;
    if (current == null) return;
    setMode(current.mode.toggled);
  }

  void setTool(EditorTool tool) {
    final current = _current;
    if (current == null) return;
    state = AsyncValue.data(
      current.copyWith(
        tool: tool,
        mode: EditorMode.editor,
        // Only the select tool acts on an existing item.
        clearSelection: tool != EditorTool.select,
      ),
    );
  }

  void updateToolSettings(ToolSettings settings) {
    final current = _current;
    if (current == null) return;
    state = AsyncValue.data(current.copyWith(toolSettings: settings));
  }

  void select(String? annotationId) {
    final current = _current;
    if (current == null) return;
    state = AsyncValue.data(
      annotationId == null
          ? current.copyWith(clearSelection: true)
          : current.copyWith(selectedAnnotationId: annotationId),
    );
  }

  void setCurrentPage(int pageIndex) {
    final current = _current;
    if (current == null) return;
    final clamped = pageIndex.clamp(0, current.pageCount - 1);
    if (clamped == current.currentPageIndex) return;
    state = AsyncValue.data(current.copyWith(currentPageIndex: clamped));
  }

  void setActiveSignature(String? assetId) {
    final current = _current;
    if (current == null) return;
    state = AsyncValue.data(current.copyWith(activeSignatureId: assetId));
  }

  // -- Placing new items ---------------------------------------------------

  /// Stamps [asset] centred on [at], sized to [widthFraction] of the page width
  /// with the signature's own aspect ratio preserved.
  ///
  /// Returns the new annotation's id so the caller can select it immediately.
  String? placeSignature({
    required SignatureAsset asset,
    required NormPoint at,
    int? pageIndex,
    double widthFraction = 0.3,
  }) {
    final current = _current;
    if (current == null) return null;
    final index = pageIndex ?? current.currentPageIndex;

    final annotation = SignatureAnnotation(
      assetId: asset.id,
      rect: _rectFor(
        current,
        index,
        at,
        widthFraction,
        asset.aspectRatio,
      ).constrained(),
    );
    _apply(
      current.project.putAnnotation(index, annotation),
      select: annotation.id,
      pageIndex: index,
    );
    return annotation.id;
  }

  /// Places a one-off picture that is not part of the signature library.
  String? placeImage({
    required String fileName,
    required NormPoint at,
    required double aspectRatio,
    int? pageIndex,
    double widthFraction = 0.4,
  }) {
    final current = _current;
    if (current == null) return null;
    final index = pageIndex ?? current.currentPageIndex;

    final annotation = ImageAnnotation(
      fileName: fileName,
      rect: _rectFor(
        current,
        index,
        at,
        widthFraction,
        aspectRatio,
      ).constrained(),
    );
    _apply(
      current.project.putAnnotation(index, annotation),
      select: annotation.id,
      pageIndex: index,
    );
    return annotation.id;
  }

  /// Creates a text box anchored at [at], using the current tool settings.
  String? placeText({
    required NormPoint at,
    String text = '',
    int? pageIndex,
    double widthFraction = 0.5,
  }) {
    final current = _current;
    if (current == null) return null;
    final index = pageIndex ?? current.currentPageIndex;
    final settings = current.toolSettings;
    final pageSize = current.visiblePageSize(index);

    // Height defaults to three lines, so an empty box is still grabbable.
    final normHeight = pageSize.height == 0
        ? 0.1
        : (settings.fontSizePt * 3.6) / pageSize.height;

    final annotation = TextAnnotation(
      text: text,
      rect: NormRect(
        at.x,
        at.y,
        widthFraction,
        normHeight,
      ).constrained(),
      fontSizePt: settings.fontSizePt,
      colorArgb: settings.textColorArgb,
      bold: settings.bold,
      italic: settings.italic,
      underline: settings.underline,
      align: settings.textAlign,
      fontFamily: settings.fontFamily,
    );
    _apply(
      current.project.putAnnotation(index, annotation),
      select: annotation.id,
      pageIndex: index,
    );
    return annotation.id;
  }

  /// Commits a finished freehand stroke set captured in page space.
  String? commitInk(List<List<NormPoint>> pageStrokes, {int? pageIndex}) {
    final current = _current;
    if (current == null) return null;
    final meaningful = pageStrokes.where((stroke) => stroke.isNotEmpty).toList();
    if (meaningful.isEmpty) return null;

    final index = pageIndex ?? current.currentPageIndex;
    final settings = current.toolSettings;
    final annotation = InkAnnotation.fromPageStrokes(
      meaningful,
      colorArgb: settings.inkColorArgb,
      strokeWidthPt: settings.strokeWidthPt,
    );
    _apply(
      current.project.putAnnotation(index, annotation),
      pageIndex: index,
    );
    return annotation.id;
  }

  String? placeHighlight(NormRect rect, {int? pageIndex}) {
    final current = _current;
    if (current == null) return null;
    if (rect.width <= 0.001 || rect.height <= 0.001) return null;

    final index = pageIndex ?? current.currentPageIndex;
    final settings = current.toolSettings;
    final annotation = HighlightAnnotation(
      rect: rect.constrained(),
      colorArgb: settings.highlightColorArgb,
      opacity: settings.highlightOpacity,
    );
    _apply(
      current.project.putAnnotation(index, annotation),
      pageIndex: index,
    );
    return annotation.id;
  }

  String? placeShape(NormRect rect, {int? pageIndex}) {
    final current = _current;
    if (current == null) return null;

    final index = pageIndex ?? current.currentPageIndex;
    final settings = current.toolSettings;
    final annotation = ShapeAnnotation(
      shape: settings.shape,
      rect: rect.constrained(),
      strokeArgb: settings.inkColorArgb,
      fillArgb: settings.shapeFillArgb,
      strokeWidthPt: settings.strokeWidthPt,
    );
    _apply(
      current.project.putAnnotation(index, annotation),
      select: annotation.id,
      pageIndex: index,
    );
    return annotation.id;
  }

  // -- Editing existing items ---------------------------------------------

  /// Replaces an annotation wholesale.
  ///
  /// [transient] suppresses the undo entry — pass true while a drag is in
  /// flight so the gesture produces one undo step, not one per frame.
  void updateAnnotation(Annotation annotation, {bool transient = false}) {
    final current = _current;
    if (current == null) return;
    final located = current.project.locateAnnotation(annotation.id);
    if (located == null) return;
    _apply(
      current.project.putAnnotation(located.pageIndex, annotation),
      pushUndo: !transient,
      autosave: !transient,
    );
  }

  /// Moves and/or resizes the selected item. Used by the drag handles.
  void transformAnnotation(
    String annotationId, {
    NormRect? rect,
    double? rotation,
    double? opacity,
    bool? locked,
    bool transient = false,
  }) {
    final current = _current;
    if (current == null) return;
    final located = current.project.locateAnnotation(annotationId);
    if (located == null) return;
    final updated = located.annotation.copyWithTransform(
      rect: rect?.constrained(),
      rotation: rotation,
      opacity: opacity,
      locked: locked,
    );
    _apply(
      current.project.putAnnotation(located.pageIndex, updated),
      pushUndo: !transient,
      autosave: !transient,
    );
  }

  void deleteAnnotation(String annotationId) {
    final current = _current;
    if (current == null) return;
    final located = current.project.locateAnnotation(annotationId);
    if (located == null) return;
    _apply(
      current.project.removeAnnotation(located.pageIndex, annotationId),
      clearSelectionIf: current.selectedAnnotationId == annotationId,
    );
  }

  void duplicateAnnotation(String annotationId) {
    final current = _current;
    if (current == null) return;
    final located = current.project.locateAnnotation(annotationId);
    if (located == null) return;

    // Offset the copy so it is visibly a second item.
    final source = located.annotation;
    final copy = _cloneWithNewId(
      source,
      source.rect.translated(0.03, 0.03).constrained(),
    );
    if (copy == null) return;
    _apply(
      current.project.putAnnotation(located.pageIndex, copy),
      select: copy.id,
    );
  }

  void bringToFront(String annotationId) => _reorder(annotationId, front: true);

  void sendToBack(String annotationId) => _reorder(annotationId, front: false);

  void _reorder(String annotationId, {required bool front}) {
    final current = _current;
    if (current == null) return;
    final located = current.project.locateAnnotation(annotationId);
    if (located == null) return;
    _apply(
      current.project.updatePage(
        located.pageIndex,
        (page) => front
            ? page.bringToFront(annotationId)
            : page.sendToBack(annotationId),
      ),
    );
  }

  /// Clears every annotation on a page, leaving the page itself in place.
  void clearPage(int pageIndex) {
    final current = _current;
    if (current == null) return;
    _apply(
      current.project.updatePage(
        pageIndex,
        (page) => page.copyWith(annotations: const []),
      ),
      clearSelectionIf: true,
    );
  }

  // -- Page operations -----------------------------------------------------

  void rotatePage(int pageIndex, {int turns = 1}) {
    final current = _current;
    if (current == null) return;
    _apply(current.project.rotatePage(pageIndex, turns));
  }

  void rotateAllPages({int turns = 1}) {
    final current = _current;
    if (current == null) return;
    _apply(current.project.rotateAllPages(turns));
  }

  void deletePage(int pageIndex) {
    final current = _current;
    if (current == null) return;
    if (current.pageCount <= 1) return;
    final project = current.project.deletePage(pageIndex);
    _apply(
      project,
      pageIndex: pageIndex.clamp(0, project.pageCount - 1),
      clearSelectionIf: true,
    );
  }

  void deletePages(Set<int> pageIndices) {
    final current = _current;
    if (current == null || pageIndices.isEmpty) return;
    final project = current.project.deletePages(pageIndices);
    if (project.pageCount == current.pageCount) return;
    _apply(
      project,
      pageIndex: current.currentPageIndex.clamp(0, project.pageCount - 1),
      clearSelectionIf: true,
    );
  }

  void movePage(int from, int to) {
    final current = _current;
    if (current == null) return;
    _apply(current.project.movePage(from, to), pageIndex: to);
  }

  void duplicatePage(int pageIndex) {
    final current = _current;
    if (current == null) return;
    _apply(current.project.duplicatePage(pageIndex), pageIndex: pageIndex + 1);
  }

  /// Inserts a blank page, matching the current page's size by default so it
  /// does not look out of place in a run of A4 or Letter pages.
  void insertBlankPage(int pageIndex, {Size? size}) {
    final current = _current;
    if (current == null) return;
    _apply(
      current.project.insertBlankPage(
        pageIndex,
        size: size ?? current.visiblePageSize(current.currentPageIndex),
      ),
      pageIndex: pageIndex,
    );
  }

  // -- Undo, redo, save ----------------------------------------------------

  void undo() {
    final current = _current;
    if (current == null || _undoStack.isEmpty) return;
    _redoStack.add(current.project);
    final project = _undoStack.removeLast();
    _setProject(current, project, clearSelection: true);
    _scheduleAutosave();
  }

  void redo() {
    final current = _current;
    if (current == null || _redoStack.isEmpty) return;
    _undoStack.add(current.project);
    final project = _redoStack.removeLast();
    _setProject(current, project, clearSelection: true);
    _scheduleAutosave();
  }

  /// Throws away every edit and returns to the original document.
  Future<void> revertAll() async {
    final current = _current;
    if (current == null) return;
    _undoStack.add(current.project);
    _redoStack.clear();
    final fresh = PdfEditProject.forDocument(
      current.document.id,
      current.sourcePageSizes.length,
    );
    _setProject(current, fresh, clearSelection: true);
    await saveNow();
  }

  /// Writes the project to disk now, cancelling any pending autosave.
  Future<void> saveNow() async {
    _autosaveTimer?.cancel();
    final current = _current;
    if (current == null || !current.hasUnsavedChanges) return;

    state = AsyncValue.data(current.copyWith(isSaving: true));
    try {
      final projects = ref.read(projectRepositoryProvider);
      final library = ref.read(libraryRepositoryProvider);

      if (current.project.isUnchanged) {
        // Nothing to store — remove the file rather than leaving a no-op.
        await projects.delete(current.document.id);
      } else {
        await projects.save(current.project);
      }

      final documents = await library.mutate(
        current.document.id,
        (meta) => meta.copyWith(
          hasEdits: !current.project.isUnchanged,
          updatedAt: DateTime.now(),
        ),
      );
      final updated = documents.firstWhere(
        (meta) => meta.id == current.document.id,
        orElse: () => current.document,
      );

      final latest = _current;
      if (latest == null) return;
      state = AsyncValue.data(
        latest.copyWith(
          document: updated,
          isSaving: false,
          // Only clear the flag if nothing changed while the write was running.
          hasUnsavedChanges: latest.project != current.project,
        ),
      );
    } on Object {
      final latest = _current;
      if (latest != null) {
        state = AsyncValue.data(latest.copyWith(isSaving: false));
      }
      rethrow;
    }
  }

  // -- Export --------------------------------------------------------------

  /// Flattens and delivers the document. Saves the project first so the export
  /// always matches what is on screen.
  Future<ExportResult> export(ExportOptions options) async {
    final current = _current;
    if (current == null) {
      throw const NotFoundException('No document is open.');
    }
    await saveNow();

    state = AsyncValue.data(_current!.copyWith(isExporting: true));
    try {
      final result = await ref
          .read(pdfExportProvider)
          .export(current.document, current.project, options);

      // Applying edits in place rewrites the file and drops the project, so the
      // open state has to be rebuilt from disk.
      if (options.target == ExportTarget.applyToLibrary) {
        await reload();
      } else {
        final latest = _current;
        if (latest != null) {
          state = AsyncValue.data(latest.copyWith(isExporting: false));
        }
      }
      return result;
    } on Object {
      final latest = _current;
      if (latest != null) {
        state = AsyncValue.data(latest.copyWith(isExporting: false));
      }
      rethrow;
    }
  }

  /// Builds the flattened bytes without delivering them, for a preview screen.
  Future<Uint8List> buildPreview({List<PageRange>? ranges}) async {
    final current = _current;
    if (current == null) {
      throw const NotFoundException('No document is open.');
    }
    return ref
        .read(pdfExportProvider)
        .build(current.document, current.project, ranges: ranges);
  }

  // -- Internals -----------------------------------------------------------

  /// The single funnel for project changes: pushes undo, updates state, marks
  /// dirty and schedules the autosave.
  void _apply(
    PdfEditProject project, {
    bool pushUndo = true,
    bool autosave = true,
    String? select,
    int? pageIndex,
    bool clearSelectionIf = false,
  }) {
    final current = _current;
    if (current == null) return;
    // The project helpers return `this` for no-ops (deleting the last page,
    // moving a page onto itself), so an identity check filters those out
    // before they pollute the undo stack.
    if (project == current.project) return;

    if (pushUndo) {
      _undoStack.add(current.project);
      if (_undoStack.length > _maxUndoSteps) {
        _undoStack.removeAt(0);
      }
      _redoStack.clear();
    }

    state = AsyncValue.data(
      current.copyWith(
        project: project,
        currentPageIndex: pageIndex == null
            ? current.currentPageIndex.clamp(0, project.pageCount - 1)
            : pageIndex.clamp(0, project.pageCount - 1),
        selectedAnnotationId: select,
        clearSelection: clearSelectionIf && select == null,
        hasUnsavedChanges: true,
        undoDepth: _undoStack.length,
        redoDepth: _redoStack.length,
      ),
    );

    if (autosave) _scheduleAutosave();
  }

  void _setProject(
    EditorState current,
    PdfEditProject project, {
    bool clearSelection = false,
  }) {
    state = AsyncValue.data(
      current.copyWith(
        project: project,
        currentPageIndex: current.currentPageIndex.clamp(
          0,
          project.pageCount - 1,
        ),
        clearSelection: clearSelection,
        hasUnsavedChanges: true,
        undoDepth: _undoStack.length,
        redoDepth: _redoStack.length,
      ),
    );
  }

  /// Debounced so a burst of drag updates results in one disk write.
  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(_autosaveDelay, () {
      // Swallowed deliberately: a failed autosave must not blow up mid-gesture.
      // The dirty flag stays set, so the next explicit save retries.
      saveNow().ignore();
    });
  }

  /// Builds a copy of [source] with a fresh id at [rect].
  Annotation? _cloneWithNewId(Annotation source, NormRect rect) =>
      switch (source) {
        SignatureAnnotation() => SignatureAnnotation(
          assetId: source.assetId,
          rect: rect,
          rotation: source.rotation,
          opacity: source.opacity,
        ),
        ImageAnnotation() => ImageAnnotation(
          fileName: source.fileName,
          rect: rect,
          rotation: source.rotation,
          opacity: source.opacity,
        ),
        TextAnnotation() => TextAnnotation(
          text: source.text,
          rect: rect,
          fontSizePt: source.fontSizePt,
          colorArgb: source.colorArgb,
          bold: source.bold,
          italic: source.italic,
          underline: source.underline,
          align: source.align,
          fontFamily: source.fontFamily,
          rotation: source.rotation,
          opacity: source.opacity,
        ),
        InkAnnotation() => InkAnnotation(
          strokes: source.strokes,
          rect: rect,
          colorArgb: source.colorArgb,
          strokeWidthPt: source.strokeWidthPt,
          rotation: source.rotation,
          opacity: source.opacity,
        ),
        ShapeAnnotation() => ShapeAnnotation(
          shape: source.shape,
          rect: rect,
          strokeArgb: source.strokeArgb,
          fillArgb: source.fillArgb,
          strokeWidthPt: source.strokeWidthPt,
          rotation: source.rotation,
          opacity: source.opacity,
        ),
        HighlightAnnotation() => HighlightAnnotation(
          rect: rect,
          colorArgb: source.colorArgb,
          rotation: source.rotation,
          opacity: source.opacity,
        ),
      };

  /// Sizes a new item to a fraction of the page width while honouring its own
  /// aspect ratio, converting through page points so a 2:1 stamp really lands
  /// twice as wide as it is tall.
  NormRect _rectFor(
    EditorState current,
    int pageIndex,
    NormPoint at,
    double widthFraction,
    double aspectRatio,
  ) {
    final pageSize = current.visiblePageSize(pageIndex);
    final width = widthFraction.clamp(0.05, 1.0);
    final safeAspect = aspectRatio <= 0 ? 1.0 : aspectRatio;
    final heightPoints = (width * pageSize.width) / safeAspect;
    final height = pageSize.height == 0 ? width : heightPoints / pageSize.height;
    return NormRect(at.x - width / 2, at.y - height / 2, width, height);
  }
}

final editorControllerProvider =
    AsyncNotifierProvider<EditorController, EditorState?>(
      EditorController.new,
    );

/// Convenience selector so widgets can watch the loaded state without
/// unwrapping [AsyncValue] every time.
final editorStateProvider = Provider<EditorState?>(
  (ref) => ref.watch(editorControllerProvider).value,
);

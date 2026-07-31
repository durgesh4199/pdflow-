import 'dart:ui';

import '../core/json_store.dart';
import 'annotation.dart';
import 'page_edit.dart';

/// The complete set of edits for one document — the app's save file.
///
/// Held immutably: every operation returns a new project, which is what lets
/// the editor keep an undo stack of plain snapshots.
class PdfEditProject {
  PdfEditProject({
    required this.documentId,
    required this.pages,
    required this.updatedAt,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Identity edit for a freshly imported document: every page, in order,
  /// unrotated and unannotated.
  factory PdfEditProject.forDocument(String documentId, int pageCount) =>
      PdfEditProject(
        documentId: documentId,
        pages: [
          for (var index = 0; index < pageCount; index++)
            PageEdit(sourceIndex: index),
        ],
        updatedAt: DateTime.now(),
      );

  factory PdfEditProject.fromJson(Map<String, dynamic> json) => PdfEditProject(
    documentId: json.str('documentId'),
    schemaVersion: json.integer('schemaVersion', 1),
    pages: [
      for (final page in json.objectList('pages')) PageEdit.fromJson(page),
    ],
    updatedAt: json.dateTime('updatedAt'),
  );

  /// Bump when the on-disk shape changes in a way that needs migrating.
  static const currentSchemaVersion = 1;

  final String documentId;
  final List<PageEdit> pages;
  final DateTime updatedAt;
  final int schemaVersion;

  int get pageCount => pages.length;

  /// True when the project would produce a file identical to the original, so
  /// the UI can skip "unsaved changes" prompts and the export can short-circuit.
  bool get isUnchanged {
    for (var index = 0; index < pages.length; index++) {
      final page = pages[index];
      if (page.sourceIndex != index ||
          page.quarterTurns != 0 ||
          page.annotations.isNotEmpty) {
        return false;
      }
    }
    return true;
  }

  /// True when pages were dropped, added or moved — the export needs a full
  /// structural rebuild rather than an in-place edit.
  bool structureDiffersFrom(int originalPageCount) {
    if (pages.length != originalPageCount) return true;
    for (var index = 0; index < pages.length; index++) {
      if (pages[index].sourceIndex != index) return true;
    }
    return false;
  }

  int get annotationCount =>
      pages.fold(0, (total, page) => total + page.annotations.length);

  /// Signature assets referenced anywhere in the project — used to stop the
  /// library from deleting a signature that is still in use.
  Set<String> get referencedSignatureIds => {
    for (final page in pages)
      for (final annotation in page.annotations)
        if (annotation is SignatureAnnotation) annotation.assetId,
  };

  Set<String> get referencedImageFiles => {
    for (final page in pages)
      for (final annotation in page.annotations)
        if (annotation is ImageAnnotation) annotation.fileName,
  };

  PageEdit? pageAt(int index) =>
      index >= 0 && index < pages.length ? pages[index] : null;

  int indexOfPage(String pageId) =>
      pages.indexWhere((page) => page.id == pageId);

  PdfEditProject copyWith({List<PageEdit>? pages}) => PdfEditProject(
    documentId: documentId,
    pages: pages ?? this.pages,
    updatedAt: DateTime.now(),
    schemaVersion: schemaVersion,
  );

  PdfEditProject replacePage(int index, PageEdit page) {
    if (index < 0 || index >= pages.length) return this;
    final updated = [...pages];
    updated[index] = page;
    return copyWith(pages: updated);
  }

  PdfEditProject updatePage(int index, PageEdit Function(PageEdit) transform) {
    final page = pageAt(index);
    if (page == null) return this;
    return replacePage(index, transform(page));
  }

  PdfEditProject deletePage(int index) {
    if (index < 0 || index >= pages.length || pages.length == 1) return this;
    final updated = [...pages]..removeAt(index);
    return copyWith(pages: updated);
  }

  PdfEditProject deletePages(Set<int> indices) {
    final kept = <PageEdit>[
      for (var index = 0; index < pages.length; index++)
        if (!indices.contains(index)) pages[index],
    ];
    // Never leave a zero-page document; the PDF spec forbids it.
    if (kept.isEmpty) return this;
    return copyWith(pages: kept);
  }

  PdfEditProject movePage(int from, int to) {
    if (from < 0 || from >= pages.length) return this;
    final target = to.clamp(0, pages.length - 1);
    if (from == target) return this;
    final updated = [...pages];
    final page = updated.removeAt(from);
    updated.insert(target, page);
    return copyWith(pages: updated);
  }

  /// Re-inserts a copy of an existing page directly after it.
  PdfEditProject duplicatePage(int index) {
    final page = pageAt(index);
    if (page == null) return this;
    final copy = PageEdit(
      sourceIndex: page.sourceIndex,
      quarterTurns: page.quarterTurns,
      annotations: page.annotations,
      blankSize: page.blankSize,
    );
    final updated = [...pages]..insert(index + 1, copy);
    return copyWith(pages: updated);
  }

  PdfEditProject insertBlankPage(
    int index, {
    Size size = PageEdit.a4PortraitPoints,
  }) {
    final updated = [...pages]
      ..insert(index.clamp(0, pages.length), PageEdit.blank(size: size));
    return copyWith(pages: updated);
  }

  PdfEditProject rotatePage(int index, int turns) =>
      updatePage(index, (page) => page.rotated(turns));

  PdfEditProject rotateAllPages(int turns) => copyWith(
    pages: [for (final page in pages) page.rotated(turns)],
  );

  /// Adds or replaces an annotation on the page at [pageIndex].
  PdfEditProject putAnnotation(int pageIndex, Annotation annotation) =>
      updatePage(pageIndex, (page) => page.withAnnotation(annotation));

  PdfEditProject removeAnnotation(int pageIndex, String annotationId) =>
      updatePage(pageIndex, (page) => page.withoutAnnotation(annotationId));

  /// Finds an annotation without the caller having to know which page it is on.
  ({int pageIndex, Annotation annotation})? locateAnnotation(
    String annotationId,
  ) {
    for (var index = 0; index < pages.length; index++) {
      final annotation = pages[index].annotationById(annotationId);
      if (annotation != null) {
        return (pageIndex: index, annotation: annotation);
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'documentId': documentId,
    'pages': [for (final page in pages) page.toJson()],
    'updatedAt': updatedAt.toIso8601String(),
  };
}

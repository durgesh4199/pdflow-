import 'dart:ui';

import '../core/ids.dart';
import '../core/json_store.dart';
import 'annotation.dart';

/// One page of the *output* document.
///
/// A page is a reference to a page of the original PDF plus the edits layered
/// on top. Deleting a page means dropping its [PageEdit] from
/// `PdfEditProject.pages`; reordering means moving it in that list. Nothing is
/// destroyed, so undo is just restoring the previous list.
class PageEdit {
  PageEdit({
    String? id,
    required this.sourceIndex,
    this.quarterTurns = 0,
    this.annotations = const [],
    this.blankSize,
  }) : id = id ?? newId();

  /// A page that is not in the original document at all.
  factory PageEdit.blank({Size size = a4PortraitPoints}) =>
      PageEdit(sourceIndex: blankSourceIndex, blankSize: size);

  factory PageEdit.fromJson(Map<String, dynamic> json) {
    final width = json.real('blankWidth');
    final height = json.real('blankHeight');
    return PageEdit(
      id: json.str('id', newId()),
      sourceIndex: json.integer('sourceIndex', blankSourceIndex),
      quarterTurns: json.integer('quarterTurns') % 4,
      annotations: [
        for (final item in json.objectList('annotations'))
          Annotation.fromJson(item),
      ],
      blankSize: width > 0 && height > 0 ? Size(width, height) : null,
    );
  }

  /// Sentinel [sourceIndex] for inserted blank pages.
  static const blankSourceIndex = -1;

  /// A4 at 72 dpi, the default for inserted pages.
  static const a4PortraitPoints = Size(595, 842);

  final String id;

  /// 0-based page index in the original PDF, or [blankSourceIndex].
  final int sourceIndex;

  /// User rotation in 90° steps, applied *on top of* whatever rotation the
  /// original page already declares.
  final int quarterTurns;

  final List<Annotation> annotations;

  /// Page size in points; only set for blank pages.
  final Size? blankSize;

  bool get isBlank => sourceIndex == blankSourceIndex;

  bool get hasAnnotations => annotations.isNotEmpty;

  PageEdit copyWith({
    int? quarterTurns,
    List<Annotation>? annotations,
    Size? blankSize,
  }) => PageEdit(
    id: id,
    sourceIndex: sourceIndex,
    quarterTurns: (quarterTurns ?? this.quarterTurns) % 4,
    annotations: annotations ?? this.annotations,
    blankSize: blankSize ?? this.blankSize,
  );

  PageEdit rotated(int turns) => copyWith(quarterTurns: quarterTurns + turns);

  PageEdit withAnnotation(Annotation annotation) {
    final index = annotations.indexWhere((item) => item.id == annotation.id);
    final updated = [...annotations];
    if (index == -1) {
      updated.add(annotation);
    } else {
      updated[index] = annotation;
    }
    return copyWith(annotations: updated);
  }

  PageEdit withoutAnnotation(String annotationId) => copyWith(
    annotations: annotations
        .where((item) => item.id != annotationId)
        .toList(growable: false),
  );

  /// Moves an annotation to the end of the list, i.e. to the front visually.
  PageEdit bringToFront(String annotationId) {
    final target = annotations.where((item) => item.id == annotationId);
    if (target.isEmpty) return this;
    return copyWith(
      annotations: [
        ...annotations.where((item) => item.id != annotationId),
        target.first,
      ],
    );
  }

  PageEdit sendToBack(String annotationId) {
    final target = annotations.where((item) => item.id == annotationId);
    if (target.isEmpty) return this;
    return copyWith(
      annotations: [
        target.first,
        ...annotations.where((item) => item.id != annotationId),
      ],
    );
  }

  Annotation? annotationById(String annotationId) {
    for (final item in annotations) {
      if (item.id == annotationId) return item;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceIndex': sourceIndex,
    'quarterTurns': quarterTurns,
    'annotations': [for (final item in annotations) item.toJson()],
    if (blankSize != null) 'blankWidth': blankSize!.width,
    if (blankSize != null) 'blankHeight': blankSize!.height,
  };
}

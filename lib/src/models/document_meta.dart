import '../core/ids.dart';
import '../core/json_store.dart';

/// A row in the document library.
///
/// Only file *names* are stored, never absolute paths: Android can hand the app
/// a different sandbox path after a reinstall or backup restore, so paths are
/// always rebuilt from `AppPaths` at read time.
class DocumentMeta {
  DocumentMeta({
    String? id,
    required this.title,
    required this.fileName,
    required this.pageCount,
    required this.sizeBytes,
    required this.importedAt,
    required this.updatedAt,
    this.thumbnailFileName,
    this.originalFileName,
    this.isFavorite = false,
    this.hasEdits = false,
    this.lastReadPage = 0,
    this.tags = const [],
  }) : id = id ?? newId();

  factory DocumentMeta.fromJson(Map<String, dynamic> json) => DocumentMeta(
    id: json.str('id', newId()),
    title: json.str('title', 'Untitled'),
    fileName: json.str('fileName'),
    pageCount: json.integer('pageCount'),
    sizeBytes: json.integer('sizeBytes'),
    importedAt: json.dateTime('importedAt'),
    updatedAt: json.dateTime('updatedAt'),
    thumbnailFileName: json.strOrNull('thumbnailFileName'),
    originalFileName: json.strOrNull('originalFileName'),
    isFavorite: json.boolean('isFavorite'),
    hasEdits: json.boolean('hasEdits'),
    lastReadPage: json.integer('lastReadPage'),
    tags: json.stringList('tags'),
  );

  final String id;

  /// Display name. Independent of [fileName] so renaming never touches disk.
  final String title;

  /// Name of the stored PDF inside the library directory.
  final String fileName;

  /// Page count of the *original* file. The edited page count comes from the
  /// project.
  final int pageCount;

  final int sizeBytes;
  final DateTime importedAt;
  final DateTime updatedAt;
  final String? thumbnailFileName;

  /// What the file was called when it was imported, kept for export defaults.
  final String? originalFileName;

  final bool isFavorite;

  /// Mirrors "the project is not empty", cached here so the library list does
  /// not have to open every project file to render a badge.
  final bool hasEdits;

  /// Furthest page reached, 1-based. Zero means never opened.
  ///
  /// Drives the accent progress rule on the home tiles — without it a library
  /// of half-read documents all look identical.
  final int lastReadPage;

  final List<String> tags;

  /// 0..1 reading progress. A single-page document that has been opened counts
  /// as finished.
  double get readProgress {
    if (pageCount <= 0 || lastReadPage <= 0) return 0;
    return (lastReadPage / pageCount).clamp(0.0, 1.0);
  }

  bool get isFinished => lastReadPage >= pageCount && pageCount > 0;

  /// The tile's second line: `24 pages · 4.2 MB`.
  String get tileMeta =>
      '$pageCount ${pageCount == 1 ? 'page' : 'pages'} · $formattedSize';

  String get formattedSize => formatBytes(sizeBytes);

  DocumentMeta copyWith({
    String? title,
    String? fileName,
    int? pageCount,
    int? sizeBytes,
    DateTime? updatedAt,
    String? thumbnailFileName,
    bool? isFavorite,
    bool? hasEdits,
    int? lastReadPage,
    List<String>? tags,
  }) => DocumentMeta(
    id: id,
    title: title ?? this.title,
    fileName: fileName ?? this.fileName,
    pageCount: pageCount ?? this.pageCount,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    importedAt: importedAt,
    updatedAt: updatedAt ?? DateTime.now(),
    thumbnailFileName: thumbnailFileName ?? this.thumbnailFileName,
    originalFileName: originalFileName,
    isFavorite: isFavorite ?? this.isFavorite,
    hasEdits: hasEdits ?? this.hasEdits,
    lastReadPage: lastReadPage ?? this.lastReadPage,
    tags: tags ?? this.tags,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'fileName': fileName,
    'pageCount': pageCount,
    'sizeBytes': sizeBytes,
    'importedAt': importedAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    if (thumbnailFileName != null) 'thumbnailFileName': thumbnailFileName,
    if (originalFileName != null) 'originalFileName': originalFileName,
    'isFavorite': isFavorite,
    'hasEdits': hasEdits,
    'lastReadPage': lastReadPage,
    'tags': tags,
  };
}

/// Formats a byte count the way the spec's tiles do: `640 KB`, `4.2 MB`.
///
/// Uses 1024-based units with one decimal only where it carries information —
/// `4.2 MB` reads better than `4.23 MB`, and `640 KB` better than `640.0 KB`.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final rounded = value >= 100 || value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);
  return '$rounded ${units[unit]}';
}

/// Sort orders offered by the library screen.
enum LibrarySort { recentlyUpdated, recentlyImported, titleAsc, titleDesc, size }

/// Sorts in place-safe fashion (returns a new list) with favourites pinned.
List<DocumentMeta> sortDocuments(
  List<DocumentMeta> documents,
  LibrarySort sort, {
  bool favoritesFirst = true,
}) {
  final sorted = [...documents];
  sorted.sort((a, b) {
    if (favoritesFirst && a.isFavorite != b.isFavorite) {
      return a.isFavorite ? -1 : 1;
    }
    return switch (sort) {
      LibrarySort.recentlyUpdated => b.updatedAt.compareTo(a.updatedAt),
      LibrarySort.recentlyImported => b.importedAt.compareTo(a.importedAt),
      LibrarySort.titleAsc =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      LibrarySort.titleDesc =>
        b.title.toLowerCase().compareTo(a.title.toLowerCase()),
      LibrarySort.size => b.sizeBytes.compareTo(a.sizeBytes),
    };
  });
  return sorted;
}

/// Where an export ends up.
enum ExportTarget {
  /// Hand the flattened file to Android's share sheet.
  share,

  /// Write the result back over the document in the app library, resetting the
  /// project so the edits become the new baseline.
  applyToLibrary,

  /// Save a flattened copy as a new library document, leaving the original and
  /// its project untouched.
  copyInLibrary,

  /// Let the user choose a location with the system file picker.
  saveToDevice,
}

/// A 1-based, inclusive page range, or null for "everything".
class PageRange {
  const PageRange(this.start, this.end);

  final int start;
  final int end;

  bool contains(int pageNumber) => pageNumber >= start && pageNumber <= end;

  int get length => end - start + 1;

  /// Parses `1-3, 5, 8-` the way a print dialog would. Returns null when the
  /// input cannot be understood, so the caller can keep the field highlighted.
  static List<PageRange>? parse(String input, int pageCount) {
    if (input.trim().isEmpty) return [PageRange(1, pageCount)];
    final ranges = <PageRange>[];
    for (final part in input.split(RegExp(r'[,;]'))) {
      final token = part.trim();
      if (token.isEmpty) continue;
      final match = RegExp(r'^(\d*)\s*-\s*(\d*)$').firstMatch(token);
      if (match != null) {
        final start = int.tryParse(match.group(1) ?? '') ?? 1;
        final end = int.tryParse(match.group(2) ?? '') ?? pageCount;
        if (start < 1 || end > pageCount || start > end) return null;
        ranges.add(PageRange(start, end));
        continue;
      }
      final single = int.tryParse(token);
      if (single == null || single < 1 || single > pageCount) return null;
      ranges.add(PageRange(single, single));
    }
    return ranges.isEmpty ? null : ranges;
  }

  /// Flattens ranges to 0-based page indices, de-duplicated and ordered.
  static List<int> toIndices(List<PageRange> ranges) {
    final indices = <int>{};
    for (final range in ranges) {
      for (var page = range.start; page <= range.end; page++) {
        indices.add(page - 1);
      }
    }
    final sorted = indices.toList()..sort();
    return sorted;
  }
}

class ExportOptions {
  const ExportOptions({
    required this.target,
    this.fileName,
    this.ranges,
    this.title,
    this.author,
  });

  final ExportTarget target;

  /// Output file name; the service supplies a sensible default when null.
  final String? fileName;

  /// Null exports every page.
  final List<PageRange>? ranges;

  /// Written into the PDF metadata.
  final String? title;
  final String? author;

  ExportOptions copyWith({
    ExportTarget? target,
    String? fileName,
    List<PageRange>? ranges,
    String? title,
    String? author,
  }) => ExportOptions(
    target: target ?? this.target,
    fileName: fileName ?? this.fileName,
    ranges: ranges ?? this.ranges,
    title: title ?? this.title,
    author: author ?? this.author,
  );
}

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Identifier for documents, pages, annotations and signature assets.
String newId() => _uuid.v4();

/// Replaces path separators and characters Android's storage layer dislikes, so
/// a user-supplied title can be used as a file name.
///
/// Separators become underscores rather than being treated as directories: a
/// document titled `Invoice 3/4` must not silently become `4`. Callers holding
/// an actual path should reduce it with [p.basename] first.
String sanitizeFileName(String name, {String fallback = 'document'}) {
  final cleaned = name
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^\.+'), '')
      .trim();
  if (cleaned.isEmpty) return fallback;
  // Leave room for a de-duplication suffix.
  return cleaned.length <= 120 ? cleaned : cleaned.substring(0, 120);
}

/// Ensures `.pdf`, without doubling an extension that is already there.
String withPdfExtension(String fileName) =>
    p.extension(fileName).toLowerCase() == '.pdf' ? fileName : '$fileName.pdf';

/// Appends ` (2)`, ` (3)`, … until [exists] reports the name is free.
String uniqueFileName(String fileName, bool Function(String candidate) exists) {
  if (!exists(fileName)) return fileName;
  final ext = p.extension(fileName);
  final stem = p.basenameWithoutExtension(fileName);
  for (var i = 2; i < 10000; i++) {
    final candidate = '$stem ($i)$ext';
    if (!exists(candidate)) return candidate;
  }
  return '$stem ${DateTime.now().microsecondsSinceEpoch}$ext';
}

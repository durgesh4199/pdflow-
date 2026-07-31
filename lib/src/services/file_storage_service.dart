import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../core/app_paths.dart';
import '../core/exceptions.dart';
import '../core/ids.dart';

/// All file creation, copying and deletion inside the app sandbox.
///
/// Centralised so name collisions, name sanitising and "delete the thumbnails
/// too" are handled in exactly one place.
class FileStorageService {
  const FileStorageService(this.paths);

  final AppPaths paths;

  // -- Library PDFs --------------------------------------------------------

  /// Picks a free file name in the library directory for [desiredName].
  String uniqueLibraryFileName(String desiredName) {
    final base = withPdfExtension(sanitizeFileName(desiredName));
    return uniqueFileName(
      base,
      (candidate) => File(paths.libraryFile(candidate)).existsSync(),
    );
  }

  /// Copies an outside file into the library, keeping the bytes untouched.
  Future<File> copyIntoLibrary(String sourcePath, String desiredName) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw NotFoundException('The file $sourcePath no longer exists.');
    }
    final target = File(paths.libraryFile(uniqueLibraryFileName(desiredName)));
    try {
      await source.copy(target.path);
      return target;
    } on Object catch (error) {
      throw StorageException('Could not copy the PDF into the app.', cause: error);
    }
  }

  Future<File> writeIntoLibrary(Uint8List bytes, String desiredName) =>
      _write(File(paths.libraryFile(uniqueLibraryFileName(desiredName))), bytes);

  /// Replaces an existing library file in place — used when edits are applied
  /// back onto the original document.
  Future<File> overwriteLibraryFile(String fileName, Uint8List bytes) =>
      _write(File(paths.libraryFile(fileName)), bytes);

  File libraryFile(String fileName) => File(paths.libraryFile(fileName));

  // -- Signatures and stamps ----------------------------------------------

  /// Signature PNGs are named by id, never by label: the label is user-editable
  /// and renaming it must not have to touch the file system.
  Future<File> writeSignature(Uint8List png) =>
      _write(File(paths.signatureFile('${newId()}.png')), png);

  File signatureFile(String fileName) => File(paths.signatureFile(fileName));

  // -- Exports ------------------------------------------------------------

  /// Writes a finished PDF into the cache directory so it can be handed to the
  /// share sheet or copied out by the user.
  Future<File> stageExport(Uint8List bytes, String fileName) async {
    final name = withPdfExtension(sanitizeFileName(fileName, fallback: 'export'));
    // Staged files are disposable, so replace rather than de-duplicate.
    final target = File(p.join(paths.exports.path, name));
    if (await target.exists()) {
      await target.delete();
    }
    return _write(target, bytes);
  }

  // -- Deletion -----------------------------------------------------------

  /// Removes a document's PDF, its project file and its cached thumbnails.
  Future<void> deleteDocumentFiles({
    required String documentId,
    required String fileName,
  }) async {
    await _deleteQuietly(libraryFile(fileName));
    await _deleteQuietly(File(paths.projectFile(documentId)));
    await deleteThumbnails(documentId);
  }

  Future<void> deleteThumbnails(String documentId) async {
    if (!await paths.thumbnails.exists()) return;
    await for (final entity in paths.thumbnails.list()) {
      if (entity is File && p.basename(entity.path).startsWith(documentId)) {
        await _deleteQuietly(entity);
      }
    }
  }

  Future<void> deleteSignature(String fileName) =>
      _deleteQuietly(signatureFile(fileName));

  /// Deletes library PDFs and signatures that no index row points at.
  ///
  /// Cheap insurance against a crash between writing a file and writing the
  /// index that references it.
  Future<int> pruneOrphans({
    required Set<String> knownPdfNames,
    required Set<String> knownSignatureNames,
  }) async {
    var removed = 0;
    removed += await _pruneDirectory(paths.library, knownPdfNames, '.pdf');
    removed += await _pruneDirectory(paths.signatures, knownSignatureNames, '.png');
    return removed;
  }

  Future<int> _pruneDirectory(
    Directory directory,
    Set<String> keep,
    String extension,
  ) async {
    if (!await directory.exists()) return 0;
    var removed = 0;
    await for (final entity in directory.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (p.extension(name).toLowerCase() != extension) continue;
      if (keep.contains(name)) continue;
      await _deleteQuietly(entity);
      removed++;
    }
    return removed;
  }

  Future<File> _write(File file, Uint8List bytes) async {
    try {
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      return await file.writeAsBytes(bytes, flush: true);
    } on Object catch (error) {
      throw StorageException(
        'Could not write ${p.basename(file.path)}. The device may be out of space.',
        cause: error,
      );
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // A file we cannot delete is not worth failing a user action over.
    }
  }
}

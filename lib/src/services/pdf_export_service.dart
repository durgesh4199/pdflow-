import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../core/exceptions.dart';
import '../core/ids.dart';
import '../models/document_meta.dart';
import '../models/edit_project.dart';
import '../models/export_options.dart';
import '../repositories/library_repository.dart';
import '../repositories/project_repository.dart';
import '../repositories/signature_repository.dart';
import 'file_storage_service.dart';
import 'pdf_composition_service.dart';
import 'pdf_import_service.dart';
import 'thumbnail_service.dart';

/// Result of a completed export, so the UI can say what happened and where.
class ExportResult {
  const ExportResult({
    required this.target,
    required this.fileName,
    this.file,
    this.savedPath,
    this.newDocument,
    this.shareStatus,
  });

  final ExportTarget target;
  final String fileName;

  /// The flattened file inside app storage, when one was produced.
  final File? file;

  /// Where the user chose to put it, for [ExportTarget.saveToDevice].
  final String? savedPath;

  /// The library row created by [ExportTarget.copyInLibrary].
  final DocumentMeta? newDocument;

  final ShareResultStatus? shareStatus;

  bool get wasDismissed => shareStatus == ShareResultStatus.dismissed;
}

/// Flattens edits into real PDF bytes and delivers them somewhere.
///
/// The flattening itself lives in [PdfCompositionService]; this class is the
/// plumbing around it — resolving asset paths, naming the output, and handling
/// the four destinations the UI offers.
class PdfExportService {
  const PdfExportService({
    required this.storage,
    required this.composition,
    required this.library,
    required this.projects,
    required this.signatures,
    required this.importer,
    required this.thumbnails,
  });

  final FileStorageService storage;
  final PdfCompositionService composition;
  final LibraryRepository library;
  final ProjectRepository projects;
  final SignatureRepository signatures;
  final PdfImportService importer;
  final ThumbnailService thumbnails;

  /// Builds the flattened PDF for [document] + [project] without delivering it.
  ///
  /// Exposed on its own so a preview screen can show the real output.
  Future<Uint8List> build(
    DocumentMeta document,
    PdfEditProject project, {
    List<PageRange>? ranges,
    String? title,
    String? author,
  }) async {
    final source = storage.libraryFile(document.fileName);
    if (!await source.exists()) {
      throw NotFoundException('The file for "${document.title}" is missing.');
    }

    return composition.compose(
      sourceBytes: await source.readAsBytes(),
      project: project,
      signaturePaths: await _signaturePaths(project),
      imagePaths: _imagePaths(project),
      title: title ?? document.title,
      author: author,
      pageIndices: ranges == null ? null : PageRange.toIndices(ranges),
    );
  }

  /// Full export: flatten, then deliver according to [options].
  Future<ExportResult> export(
    DocumentMeta document,
    PdfEditProject project,
    ExportOptions options,
  ) async {
    final fileName = withPdfExtension(
      sanitizeFileName(
        options.fileName ?? _defaultName(document, options),
        fallback: 'document',
      ),
    );

    final bytes = await build(
      document,
      project,
      ranges: options.ranges,
      title: options.title,
      author: options.author,
    );

    return switch (options.target) {
      ExportTarget.share => _share(bytes, fileName, document),
      ExportTarget.saveToDevice => _saveToDevice(bytes, fileName),
      ExportTarget.copyInLibrary => _copyInLibrary(bytes, fileName, document),
      ExportTarget.applyToLibrary => _applyToLibrary(bytes, fileName, document),
    };
  }

  Future<ExportResult> _share(
    Uint8List bytes,
    String fileName,
    DocumentMeta document,
  ) async {
    final file = await storage.stageExport(bytes, fileName);
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf', name: fileName)],
        subject: document.title,
      ),
    );
    return ExportResult(
      target: ExportTarget.share,
      fileName: fileName,
      file: file,
      shareStatus: result.status,
    );
  }

  Future<ExportResult> _saveToDevice(Uint8List bytes, String fileName) async {
    // On Android the picker writes the bytes itself through the storage access
    // framework, so no extra permission is needed.
    final savedPath = await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      bytes: bytes,
    );
    return ExportResult(
      target: ExportTarget.saveToDevice,
      fileName: fileName,
      savedPath: savedPath,
    );
  }

  Future<ExportResult> _copyInLibrary(
    Uint8List bytes,
    String fileName,
    DocumentMeta document,
  ) async {
    final created = await importer.importBytes(
      bytes,
      title: p.basenameWithoutExtension(fileName),
      originalFileName: document.originalFileName,
    );
    return ExportResult(
      target: ExportTarget.copyInLibrary,
      fileName: fileName,
      newDocument: created,
    );
  }

  /// Writes the flattened result over the library copy and clears the project,
  /// making the edits the new baseline.
  ///
  /// Destructive by design — the caller is expected to have confirmed with the
  /// user, since the unflattened edits cannot be recovered afterwards.
  Future<ExportResult> _applyToLibrary(
    Uint8List bytes,
    String fileName,
    DocumentMeta document,
  ) async {
    final file = await storage.overwriteLibraryFile(document.fileName, bytes);

    await projects.delete(document.id);
    await storage.deleteThumbnails(document.id);

    final structure = await composition.readStructure(bytes);
    var updated = document.copyWith(
      pageCount: structure.pageCount,
      sizeBytes: await file.length(),
      hasEdits: false,
      updatedAt: DateTime.now(),
    );

    final cover = await thumbnails.thumbnail(
      document.id,
      file.path,
      refresh: true,
    );
    if (cover != null) {
      updated = updated.copyWith(thumbnailFileName: p.basename(cover.path));
    }
    await library.update(updated);

    return ExportResult(
      target: ExportTarget.applyToLibrary,
      fileName: fileName,
      file: file,
    );
  }

  /// Concatenates library documents into a new one.
  Future<DocumentMeta> mergeDocuments(
    List<DocumentMeta> documents, {
    String? title,
  }) async {
    if (documents.length < 2) {
      throw const ExportException('Pick at least two documents to merge.');
    }
    final payloads = <Uint8List>[];
    for (final document in documents) {
      final file = storage.libraryFile(document.fileName);
      if (!await file.exists()) {
        throw NotFoundException('The file for "${document.title}" is missing.');
      }
      payloads.add(await file.readAsBytes());
    }
    final merged = await composition.merge(payloads);
    return importer.importBytes(
      merged,
      title: title ?? '${documents.first.title} + ${documents.length - 1} more',
    );
  }

  /// Pulls a subset of pages out into a new library document.
  Future<DocumentMeta> splitOut(
    DocumentMeta document,
    List<int> pageIndices, {
    String? title,
  }) async {
    final file = storage.libraryFile(document.fileName);
    if (!await file.exists()) {
      throw NotFoundException('The file for "${document.title}" is missing.');
    }
    final extracted = await composition.extractPages(
      await file.readAsBytes(),
      pageIndices,
    );
    return importer.importBytes(
      extracted,
      title: title ?? '${document.title} (extract)',
    );
  }

  String _defaultName(DocumentMeta document, ExportOptions options) {
    if (options.target == ExportTarget.copyInLibrary) {
      return '${document.title} (edited)';
    }
    return document.title;
  }

  /// Resolves signature asset ids to on-disk PNG paths for the isolate.
  Future<Map<String, String>> _signaturePaths(PdfEditProject project) async {
    final referenced = project.referencedSignatureIds;
    if (referenced.isEmpty) return const {};
    final paths = <String, String>{};
    for (final asset in await signatures.all()) {
      if (!referenced.contains(asset.id)) continue;
      paths[asset.id] = storage.signatureFile(asset.fileName).path;
    }
    return paths;
  }

  Map<String, String> _imagePaths(PdfEditProject project) => {
    for (final fileName in project.referencedImageFiles)
      fileName: storage.signatureFile(fileName).path,
  };
}

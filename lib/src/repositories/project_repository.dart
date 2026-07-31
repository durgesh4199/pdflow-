import 'dart:io';

import '../core/app_paths.dart';
import '../core/json_store.dart';
import '../models/edit_project.dart';

/// Stores one edit project per document as `<documentId>.json`.
///
/// Separate files rather than one big index: a project holds every stroke the
/// user has drawn, so it can get large, and only one is ever open at a time.
class ProjectRepository {
  const ProjectRepository(this.paths);

  final AppPaths paths;

  JsonStore _storeFor(String documentId) =>
      JsonStore(File(paths.projectFile(documentId)));

  /// Loads the saved project, or a fresh identity project when there is none.
  ///
  /// [pageCount] is the original document's page count, used to seed a new
  /// project.
  Future<PdfEditProject> load(String documentId, int pageCount) async {
    final json = await _storeFor(documentId).readObject();
    if (json == null) {
      return PdfEditProject.forDocument(documentId, pageCount);
    }
    final project = PdfEditProject.fromJson(json);
    if (project.pages.isEmpty) {
      return PdfEditProject.forDocument(documentId, pageCount);
    }
    return project;
  }

  Future<bool> exists(String documentId) =>
      File(paths.projectFile(documentId)).exists();

  Future<void> save(PdfEditProject project) =>
      _storeFor(project.documentId).write(project.toJson());

  /// Removes the saved edits, returning the document to its original state.
  Future<void> delete(String documentId) => _storeFor(documentId).delete();
}

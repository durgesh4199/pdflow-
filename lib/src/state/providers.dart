import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_paths.dart';
import '../models/app_settings.dart';
import '../repositories/library_repository.dart';
import '../repositories/project_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/signature_repository.dart';
import '../services/file_storage_service.dart';
import '../services/pdf_composition_service.dart';
import '../services/pdf_export_service.dart';
import '../services/pdf_import_service.dart';
import '../services/pdf_render_service.dart';
import '../services/permission_service.dart';
import '../services/signature_service.dart';
import '../services/thumbnail_service.dart';

/// Resolved once during bootstrap and injected via `ProviderScope.overrides`.
///
/// Kept synchronous so every service below can be a plain [Provider] instead of
/// each one having to await a future.
final appPathsProvider = Provider<AppPaths>(
  (ref) => throw StateError(
    'appPathsProvider must be overridden in ProviderScope. '
    'Call bootstrap() from main() and pass the returned overrides.',
  ),
);

/// Settings as read from disk during bootstrap, injected the same way as
/// [appPathsProvider] so the first frame renders with the real values.
final initialSettingsProvider = Provider<AppSettings>(
  (ref) => throw StateError(
    'initialSettingsProvider must be overridden in ProviderScope. '
    'Call bootstrap() from main() and pass the returned overrides.',
  ),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(appPathsProvider)),
);

final fileStorageProvider = Provider<FileStorageService>(
  (ref) => FileStorageService(ref.watch(appPathsProvider)),
);

final pdfRenderProvider = Provider<PdfRenderService>(
  (ref) => const PdfRenderService(),
);

final pdfCompositionProvider = Provider<PdfCompositionService>(
  (ref) => const PdfCompositionService(),
);

final thumbnailProvider = Provider<ThumbnailService>(
  (ref) => ThumbnailService(
    ref.watch(appPathsProvider),
    ref.watch(pdfRenderProvider),
  ),
);

final permissionProvider = Provider<PermissionService>(
  (ref) => const PermissionService(),
);

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(ref.watch(appPathsProvider)),
);

final projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => ProjectRepository(ref.watch(appPathsProvider)),
);

final signatureRepositoryProvider = Provider<SignatureRepository>(
  (ref) => SignatureRepository(ref.watch(appPathsProvider)),
);

final pdfImportProvider = Provider<PdfImportService>(
  (ref) => PdfImportService(
    storage: ref.watch(fileStorageProvider),
    renderer: ref.watch(pdfRenderProvider),
    thumbnails: ref.watch(thumbnailProvider),
    library: ref.watch(libraryRepositoryProvider),
  ),
);

final pdfExportProvider = Provider<PdfExportService>(
  (ref) => PdfExportService(
    storage: ref.watch(fileStorageProvider),
    composition: ref.watch(pdfCompositionProvider),
    library: ref.watch(libraryRepositoryProvider),
    projects: ref.watch(projectRepositoryProvider),
    signatures: ref.watch(signatureRepositoryProvider),
    importer: ref.watch(pdfImportProvider),
    thumbnails: ref.watch(thumbnailProvider),
  ),
);

final signatureServiceProvider = Provider<SignatureService>(
  (ref) => SignatureService(
    storage: ref.watch(fileStorageProvider),
    repository: ref.watch(signatureRepositoryProvider),
    permissions: ref.watch(permissionProvider),
  ),
);

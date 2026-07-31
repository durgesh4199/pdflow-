/// Public surface of the app's non-UI layer.
///
/// The UI imports this one file rather than reaching into `src/`, so the
/// internal layout can change without touching screens and widgets.
library;

export 'src/bootstrap.dart';
export 'src/core/app_paths.dart';
export 'src/core/exceptions.dart';
export 'src/core/ids.dart';
export 'src/core/json_store.dart';
export 'src/models/annotation.dart';
export 'src/models/app_settings.dart';
export 'src/models/document_meta.dart';
export 'src/models/edit_project.dart';
export 'src/models/editor_mode.dart';
export 'src/models/export_options.dart';
export 'src/models/geometry.dart';
export 'src/models/page_edit.dart';
export 'src/models/signature_asset.dart';
export 'src/repositories/library_repository.dart';
export 'src/repositories/project_repository.dart';
export 'src/repositories/settings_repository.dart';
export 'src/repositories/signature_repository.dart';
export 'src/services/file_storage_service.dart';
export 'src/services/pdf_composition_service.dart';
export 'src/services/pdf_export_service.dart';
export 'src/services/pdf_import_service.dart';
export 'src/services/pdf_render_service.dart';
export 'src/services/permission_service.dart';
export 'src/services/signature_service.dart';
export 'src/services/thumbnail_service.dart';
export 'src/state/editor_controller.dart';
export 'src/state/editor_state.dart';
export 'src/state/library_controller.dart';
export 'src/state/providers.dart';
export 'src/state/settings_controller.dart';
export 'src/state/signature_controller.dart';
export 'src/ui/app.dart';
export 'src/ui/theme/nocturne.dart';
export 'src/ui/theme/pdflow_theme.dart';

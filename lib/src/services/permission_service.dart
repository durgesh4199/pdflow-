import 'package:permission_handler/permission_handler.dart';

import '../core/exceptions.dart';

/// The few runtime permissions this app actually needs.
///
/// Deliberately short: PDFs are imported through the system file picker and
/// exported through the storage access framework, and gallery images come from
/// the Android photo picker — none of which require a permission grant. Only the
/// camera does.
class PermissionService {
  const PermissionService();

  /// Requests camera access, throwing [PermissionDeniedException] if refused.
  Future<void> ensureCamera() => _ensure(
    Permission.camera,
    'Camera access is needed to photograph your signature.',
  );

  Future<bool> hasCamera() => Permission.camera.isGranted;

  /// Opens the system settings page, for when a permission is permanently
  /// denied and re-prompting is no longer possible.
  Future<bool> openSettings() => openAppSettings();

  Future<void> _ensure(Permission permission, String message) async {
    final status = await permission.request();
    if (status.isGranted || status.isLimited) return;
    throw PermissionDeniedException(
      message,
      permanentlyDenied: status.isPermanentlyDenied,
    );
  }
}

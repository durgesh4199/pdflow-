import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../core/exceptions.dart';
import '../models/signature_asset.dart';
import '../repositories/signature_repository.dart';
import 'file_storage_service.dart';
import 'permission_service.dart';

/// How aggressively a photographed signature is cleaned up.
class SignatureCleanup {
  const SignatureCleanup({
    this.removeBackground = true,
    this.threshold = 0.72,
    this.inkColorArgb,
    this.trim = true,
    this.maxDimension = 1400,
  });

  /// Straight pass-through, for a signature that is already transparent —
  /// e.g. one the user drew on screen.
  static const none = SignatureCleanup(removeBackground: false, trim: true);

  /// Turns paper white into transparency.
  final bool removeBackground;

  /// Normalized luminance at and above which a pixel counts as background.
  /// Higher keeps more of the faint strokes; lower gives a cleaner cut.
  final double threshold;

  /// Recolours the ink. Null keeps the original pen colour.
  final int? inkColorArgb;

  /// Crops away the empty margin so the stamp's box hugs the strokes.
  final bool trim;

  /// Longest side of the stored PNG, in pixels.
  final int maxDimension;

  SignatureCleanup copyWith({
    bool? removeBackground,
    double? threshold,
    int? inkColorArgb,
    bool clearInkColor = false,
    bool? trim,
    int? maxDimension,
  }) => SignatureCleanup(
    removeBackground: removeBackground ?? this.removeBackground,
    threshold: threshold ?? this.threshold,
    inkColorArgb: clearInkColor ? null : (inkColorArgb ?? this.inkColorArgb),
    trim: trim ?? this.trim,
    maxDimension: maxDimension ?? this.maxDimension,
  );
}

/// A processed signature that has not been saved yet, so a preview screen can
/// let the user tune the cleanup before committing.
class SignaturePreview {
  const SignaturePreview({
    required this.png,
    required this.width,
    required this.height,
    required this.source,
  });

  final Uint8List png;
  final int width;
  final int height;
  final SignatureSource source;

  double get aspectRatio => height == 0 ? 1 : width / height;
}

/// Captures, cleans up and stores signature images.
class SignatureService {
  SignatureService({
    required this.storage,
    required this.repository,
    required this.permissions,
    ImagePicker? imagePicker,
  }) : _imagePicker = imagePicker ?? ImagePicker();

  final FileStorageService storage;
  final SignatureRepository repository;
  final PermissionService permissions;
  final ImagePicker _imagePicker;

  /// Photographs a signature on paper. Returns null if the user cancels.
  Future<SignaturePreview?> captureFromCamera({
    SignatureCleanup cleanup = const SignatureCleanup(),
  }) async {
    await permissions.ensureCamera();
    final shot = await _imagePicker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
    );
    if (shot == null) return null;
    return process(
      await shot.readAsBytes(),
      cleanup: cleanup,
      source: SignatureSource.photo,
    );
  }

  /// Picks an existing photo. The Android photo picker needs no permission.
  Future<SignaturePreview?> pickFromGallery({
    SignatureCleanup cleanup = const SignatureCleanup(),
  }) async {
    final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    return process(
      await picked.readAsBytes(),
      cleanup: cleanup,
      source: SignatureSource.photo,
    );
  }

  /// Picks any image file, including a PNG that already has transparency.
  Future<SignaturePreview?> pickImageFile({
    SignatureCleanup? cleanup,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    final path = result?.files.singleOrNull?.path;
    if (path == null) return null;

    // A PNG is likely already cut out; anything else came from a camera roll.
    final isPng = p.extension(path).toLowerCase() == '.png';
    return process(
      await File(path).readAsBytes(),
      cleanup: cleanup ?? (isPng ? SignatureCleanup.none : const SignatureCleanup()),
      source: SignatureSource.imported,
    );
  }

  /// Cleans up raw image bytes without saving them.
  ///
  /// Also the entry point for a signature drawn on screen: pass the PNG from a
  /// `RepaintBoundary` with [SignatureCleanup.none].
  Future<SignaturePreview> process(
    Uint8List bytes, {
    SignatureCleanup cleanup = const SignatureCleanup(),
    SignatureSource source = SignatureSource.imported,
  }) async {
    final result = await Isolate.run(() => _processImage(bytes, cleanup));
    if (result == null) {
      throw const InvalidPdfException('That image could not be read.');
    }
    return SignaturePreview(
      png: result.png,
      width: result.width,
      height: result.height,
      source: source,
    );
  }

  /// Writes a previewed signature to disk and adds it to the library.
  Future<SignatureAsset> save(
    SignaturePreview preview, {
    required String label,
    bool makeDefault = false,
  }) async {
    final file = await storage.writeSignature(preview.png);
    final asset = SignatureAsset(
      label: label.trim().isEmpty ? 'Signature' : label.trim(),
      fileName: p.basename(file.path),
      pixelWidth: preview.width,
      pixelHeight: preview.height,
      createdAt: DateTime.now(),
      source: preview.source,
      // The first signature saved becomes the default automatically.
      isDefault: makeDefault || (await repository.all()).isEmpty,
    );
    await repository.add(asset);
    return asset;
  }

  /// Deletes a signature and its PNG.
  ///
  /// [inUseBy] lets the caller block deletion of a signature still stamped in a
  /// document; pass the referencing document titles to produce a clear message.
  Future<void> delete(String assetId, {List<String> inUseBy = const []}) async {
    if (inUseBy.isNotEmpty) {
      throw StorageException(
        'That signature is still used in ${inUseBy.join(', ')}.',
      );
    }
    final asset = await repository.byId(assetId);
    if (asset == null) {
      throw const NotFoundException('That signature no longer exists.');
    }
    await repository.remove(assetId);
    await storage.deleteSignature(asset.fileName);
  }

  /// Stores a one-off picture for a single document, outside the reusable
  /// signature library. Returns the file name to put in an `ImageAnnotation`.
  Future<String> saveDocumentImage(Uint8List bytes) async {
    final preview = await process(bytes, cleanup: SignatureCleanup.none);
    final file = await storage.writeSignature(preview.png);
    return p.basename(file.path);
  }
}

/// Result of the isolate-side image work.
class _ProcessedImage {
  const _ProcessedImage(this.png, this.width, this.height);

  final Uint8List png;
  final int width;
  final int height;
}

/// Decode, key out the paper, trim, downscale, re-encode.
///
/// Alpha is derived from luminance rather than thresholded to a hard on/off, so
/// the anti-aliased edges of the pen stroke survive and the stamp does not look
/// cut out with scissors.
_ProcessedImage? _processImage(Uint8List bytes, SignatureCleanup cleanup) {
  var image = img.decodeImage(bytes);
  if (image == null) return null;

  if (image.numChannels != 4) {
    image = image.convert(numChannels: 4, alpha: 255);
  }

  if (cleanup.removeBackground) {
    final threshold = cleanup.threshold.clamp(0.05, 0.99);
    final ink = cleanup.inkColorArgb;
    final inkR = ink == null ? 0 : (ink >> 16) & 0xff;
    final inkG = ink == null ? 0 : (ink >> 8) & 0xff;
    final inkB = ink == null ? 0 : ink & 0xff;

    for (final pixel in image) {
      final luminance = pixel.luminanceNormalized;
      if (luminance >= threshold) {
        pixel.setRgba(0, 0, 0, 0);
        continue;
      }
      final alpha = ((threshold - luminance) / threshold * 255)
          .clamp(0, 255)
          .round();
      if (ink == null) {
        pixel.a = alpha;
      } else {
        pixel.setRgba(inkR, inkG, inkB, alpha);
      }
    }
  }

  if (cleanup.trim) {
    final trimmed = img.trim(
      image,
      mode: cleanup.removeBackground
          ? img.TrimMode.transparent
          : img.TrimMode.topLeftColor,
      padding: 2,
    );
    // A blank page trims to nothing; keep the original so the user sees why.
    if (trimmed.width > 1 && trimmed.height > 1) {
      image = trimmed;
    }
  }

  final longest = image.width > image.height ? image.width : image.height;
  if (longest > cleanup.maxDimension) {
    final scale = cleanup.maxDimension / longest;
    image = img.copyResize(
      image,
      width: (image.width * scale).round().clamp(1, cleanup.maxDimension),
      height: (image.height * scale).round().clamp(1, cleanup.maxDimension),
      interpolation: img.Interpolation.cubic,
    );
  }

  return _ProcessedImage(img.encodePng(image), image.width, image.height);
}

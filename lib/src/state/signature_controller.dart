import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/signature_asset.dart';
import '../services/signature_service.dart';
import 'providers.dart';

/// The reusable signature and stamp library.
class SignatureController extends AsyncNotifier<List<SignatureAsset>> {
  @override
  Future<List<SignatureAsset>> build() =>
      ref.read(signatureRepositoryProvider).all();

  Future<void> refresh() async {
    ref.read(signatureRepositoryProvider).invalidate();
    state = await AsyncValue.guard(
      () => ref.read(signatureRepositoryProvider).all(),
    );
  }

  /// Photographs a signature. Returns null if the user cancelled, so the caller
  /// can tell "cancelled" apart from "failed".
  Future<SignaturePreview?> captureFromCamera({
    SignatureCleanup cleanup = const SignatureCleanup(),
  }) => ref.read(signatureServiceProvider).captureFromCamera(cleanup: cleanup);

  Future<SignaturePreview?> pickFromGallery({
    SignatureCleanup cleanup = const SignatureCleanup(),
  }) => ref.read(signatureServiceProvider).pickFromGallery(cleanup: cleanup);

  Future<SignaturePreview?> pickImageFile({SignatureCleanup? cleanup}) =>
      ref.read(signatureServiceProvider).pickImageFile(cleanup: cleanup);

  /// Re-runs the cleanup on the same source bytes.
  ///
  /// Lets the cleanup screen offer a live threshold slider without asking the
  /// user to retake the photo.
  Future<SignaturePreview> reprocess(
    Uint8List sourceBytes, {
    required SignatureCleanup cleanup,
    SignatureSource source = SignatureSource.photo,
  }) => ref
      .read(signatureServiceProvider)
      .process(sourceBytes, cleanup: cleanup, source: source);

  /// Accepts a signature drawn on screen, already transparent.
  Future<SignaturePreview> fromDrawing(Uint8List png) => ref
      .read(signatureServiceProvider)
      .process(
        png,
        cleanup: SignatureCleanup.none,
        source: SignatureSource.drawn,
      );

  Future<SignatureAsset> save(
    SignaturePreview preview, {
    required String label,
    bool makeDefault = false,
  }) async {
    final asset = await ref
        .read(signatureServiceProvider)
        .save(preview, label: label, makeDefault: makeDefault);
    state = AsyncValue.data(await ref.read(signatureRepositoryProvider).all());
    return asset;
  }

  Future<void> rename(String assetId, String label) async {
    final assets = await ref
        .read(signatureRepositoryProvider)
        .rename(assetId, label);
    state = AsyncValue.data(assets);
  }

  Future<void> setDefault(String assetId) async {
    final assets = await ref
        .read(signatureRepositoryProvider)
        .setDefault(assetId);
    state = AsyncValue.data(assets);
  }

  /// Deletes a signature. Pass the titles of documents still using it to block
  /// the delete with a clear message instead of leaving broken stamps behind.
  Future<void> delete(String assetId, {List<String> inUseBy = const []}) async {
    await ref
        .read(signatureServiceProvider)
        .delete(assetId, inUseBy: inUseBy);
    state = AsyncValue.data(await ref.read(signatureRepositoryProvider).all());
  }
}

final signatureControllerProvider =
    AsyncNotifierProvider<SignatureController, List<SignatureAsset>>(
      SignatureController.new,
    );

/// The signature the picker should offer first.
final preferredSignatureProvider = FutureProvider<SignatureAsset?>(
  (ref) async {
    // Depend on the list so this refreshes whenever a signature is added.
    ref.watch(signatureControllerProvider);
    return ref.read(signatureRepositoryProvider).preferred();
  },
);

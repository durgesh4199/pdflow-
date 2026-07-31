import '../core/app_paths.dart';
import '../core/exceptions.dart';
import '../core/json_store.dart';
import '../models/signature_asset.dart';

/// The signature and stamp library, indexed the same way as documents.
class SignatureRepository {
  SignatureRepository(this.paths) : _store = JsonStore(paths.signatureIndex);

  final AppPaths paths;
  final JsonStore _store;

  List<SignatureAsset>? _cache;

  Future<List<SignatureAsset>> all() async {
    final cached = _cache;
    if (cached != null) return cached;
    final rows = await _store.readObjectList();
    final assets = [for (final row in rows) SignatureAsset.fromJson(row)];
    _cache = assets;
    return assets;
  }

  Future<SignatureAsset?> byId(String assetId) async {
    for (final asset in await all()) {
      if (asset.id == assetId) return asset;
    }
    return null;
  }

  /// The signature the picker should preselect: the explicit default, otherwise
  /// the most recently created one.
  Future<SignatureAsset?> preferred() async {
    final assets = await all();
    if (assets.isEmpty) return null;
    for (final asset in assets) {
      if (asset.isDefault) return asset;
    }
    final sorted = [...assets]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sorted.first;
  }

  Future<List<SignatureAsset>> add(SignatureAsset asset) async {
    final assets = [...await all(), asset];
    await _persist(asset.isDefault ? _applyDefault(assets, asset.id) : assets);
    return _cache!;
  }

  Future<List<SignatureAsset>> rename(String assetId, String label) =>
      mutate(assetId, (asset) => asset.copyWith(label: label));

  /// Makes [assetId] the default, clearing the flag on every other asset.
  Future<List<SignatureAsset>> setDefault(String assetId) async {
    final assets = await all();
    if (!assets.any((asset) => asset.id == assetId)) {
      throw const NotFoundException('That signature no longer exists.');
    }
    await _persist(_applyDefault([...assets], assetId));
    return _cache!;
  }

  Future<List<SignatureAsset>> mutate(
    String assetId,
    SignatureAsset Function(SignatureAsset) transform,
  ) async {
    final assets = [...await all()];
    final index = assets.indexWhere((asset) => asset.id == assetId);
    if (index == -1) {
      throw const NotFoundException('That signature no longer exists.');
    }
    assets[index] = transform(assets[index]);
    await _persist(assets);
    return assets;
  }

  Future<List<SignatureAsset>> remove(String assetId) async {
    final assets = [
      for (final asset in await all())
        if (asset.id != assetId) asset,
    ];
    await _persist(assets);
    return assets;
  }

  /// File names still referenced by the index, for orphan pruning.
  Future<Set<String>> knownFileNames() async =>
      {for (final asset in await all()) asset.fileName};

  void invalidate() => _cache = null;

  List<SignatureAsset> _applyDefault(
    List<SignatureAsset> assets,
    String assetId,
  ) => [
    for (final asset in assets) asset.copyWith(isDefault: asset.id == assetId),
  ];

  Future<void> _persist(List<SignatureAsset> assets) async {
    await _store.write([for (final asset in assets) asset.toJson()]);
    _cache = assets;
  }
}

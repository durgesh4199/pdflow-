import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/app_paths.dart';
import '../core/json_store.dart';
import '../models/app_settings.dart';

/// Persists [AppSettings] as a single JSON file, alongside the other indexes.
///
/// No `shared_preferences` dependency: the app already owns a documents
/// directory and an atomic JSON writer, and one more plugin for three booleans
/// would not earn its place.
class SettingsRepository {
  SettingsRepository(this.paths)
    : _store = JsonStore(File(p.join(paths.root.path, 'settings.json')));

  final AppPaths paths;
  final JsonStore _store;

  Future<AppSettings> load() async {
    final json = await _store.readObject();
    return json == null ? const AppSettings() : AppSettings.fromJson(json);
  }

  Future<void> save(AppSettings settings) => _store.write(settings.toJson());
}

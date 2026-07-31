import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import 'providers.dart';

/// Reads and writes the app's few preferences.
///
/// Exposes a synchronous [AppSettings] rather than an `AsyncValue`: the file is
/// tiny, it is read once during bootstrap, and every screen that needs a setting
/// would otherwise have to handle a loading state for a value that is never
/// really absent.
class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    // Seeded from the bootstrap read so the first frame already has the real
    // values; see initialSettingsProvider.
    return ref.watch(initialSettingsProvider);
  }

  void setThemeMode(AppThemeMode mode) => _update(
    state.copyWith(themeMode: mode),
  );

  void setReadingTint(bool enabled) => _update(
    state.copyWith(readingTint: enabled),
  );

  void setKeepScreenOn(bool enabled) => _update(
    state.copyWith(keepScreenOn: enabled),
  );

  void _update(AppSettings next) {
    state = next;
    // Fire and forget: a failed preference write should not interrupt a toggle.
    ref.read(settingsRepositoryProvider).save(next).ignore();
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

import '../core/json_store.dart';

/// The theme options the Settings screen offers.
///
/// Light and system are declared but not usable: Nocturne has no light ramp, so
/// the spec deliberately shows the segments disabled rather than pretending the
/// choice exists. Keeping them in the enum means the day a light ramp lands, the
/// stored value and the control already fit.
enum AppThemeMode {
  dark,
  light,
  system;

  /// Whether the app can actually render in this mode today.
  bool get isAvailable => this == AppThemeMode.dark;
}

class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.dark,
    this.readingTint = true,
    this.keepScreenOn = false,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    themeMode: json.enumByName(
      'themeMode',
      AppThemeMode.values,
      AppThemeMode.dark,
    ),
    readingTint: json.boolean('readingTint', true),
    keepScreenOn: json.boolean('keepScreenOn'),
  );

  final AppThemeMode themeMode;

  /// Warms the page surface slightly while reading, to take the edge off a pure
  /// white scan on an OLED panel at night.
  final bool readingTint;

  /// Stored preference only — see `SettingsScreen` for why it does not yet hold
  /// the screen awake.
  final bool keepScreenOn;

  /// The mode actually in force, which is [AppThemeMode.dark] until a light ramp
  /// exists no matter what is stored.
  AppThemeMode get effectiveThemeMode =>
      themeMode.isAvailable ? themeMode : AppThemeMode.dark;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    bool? readingTint,
    bool? keepScreenOn,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    readingTint: readingTint ?? this.readingTint,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
  );

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode.name,
    'readingTint': readingTint,
    'keepScreenOn': keepScreenOn,
  };
}

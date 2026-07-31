import 'dart:convert';
import 'dart:io';

import 'exceptions.dart';

/// Reads and writes a single JSON file with a write-to-temp-then-rename step so
/// a crash mid-write cannot leave a half-written index behind.
class JsonStore {
  const JsonStore(this.file);

  final File file;

  Future<Map<String, dynamic>?> readObject() async {
    final decoded = await _read();
    if (decoded == null) return null;
    if (decoded is! Map<String, dynamic>) {
      throw StorageException('${file.path} does not contain a JSON object.');
    }
    return decoded;
  }

  /// Returns an empty list when the file is missing, so first launch is not a
  /// special case for callers.
  Future<List<Map<String, dynamic>>> readObjectList() async {
    final decoded = await _read();
    if (decoded == null) return const [];
    if (decoded is! List) {
      throw StorageException('${file.path} does not contain a JSON array.');
    }
    return decoded.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  Future<void> write(Object? json) async {
    try {
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(json), flush: true);
      await temp.rename(file.path);
    } on Object catch (error) {
      throw StorageException('Could not save ${file.path}.', cause: error);
    }
  }

  Future<void> delete() async {
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<Object?> _read() async {
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on FormatException catch (error) {
      throw StorageException('${file.path} is corrupted.', cause: error);
    }
  }
}

/// Helpers for hand-written `fromJson` constructors — a missing or wrong-typed
/// field falls back instead of throwing, so an index written by an older build
/// still loads.
extension JsonMapReader on Map<String, dynamic> {
  String str(String key, [String fallback = '']) {
    final value = this[key];
    return value is String ? value : fallback;
  }

  String? strOrNull(String key) {
    final value = this[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  int integer(String key, [int fallback = 0]) {
    final value = this[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return fallback;
  }

  double real(String key, [double fallback = 0]) {
    final value = this[key];
    if (value is num) return value.toDouble();
    return fallback;
  }

  bool boolean(String key, [bool fallback = false]) {
    final value = this[key];
    return value is bool ? value : fallback;
  }

  List<Map<String, dynamic>> objectList(String key) {
    final value = this[key];
    if (value is! List) return const [];
    return value.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  List<String> stringList(String key) {
    final value = this[key];
    if (value is! List) return const [];
    return value.whereType<String>().toList(growable: false);
  }

  DateTime dateTime(String key) {
    final value = this[key];
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// Resolves an enum by name, falling back when the stored name is unknown.
  T enumByName<T extends Enum>(String key, List<T> values, T fallback) {
    final name = this[key];
    if (name is! String) return fallback;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}

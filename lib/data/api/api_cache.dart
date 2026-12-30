import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class _CacheEntry {
  _CacheEntry(this.data, this.savedAt);

  final Map<String, dynamic> data;
  final DateTime savedAt;

  bool isExpired(Duration ttl) => DateTime.now().difference(savedAt) > ttl;
}

/// Caché de respuestas JSON con copia en memoria y persistencia en archivos.
///
/// Los archivos viven en el directorio de caché de la app; SharedPreferences
/// queda reservado para ajustes pequeños y datos de la biblioteca.
class ApiCache {
  ApiCache();

  final Map<String, _CacheEntry> _memory = {};
  Future<Directory?>? _directoryFuture;
  int _writes = 0;

  static const int _maxEntries = 300;
  static const int _pruneEveryWrites = 20;

  Future<Directory?> _directory() {
    return _directoryFuture ??= () async {
      try {
        final base = await getApplicationCacheDirectory();
        final directory = Directory(
          '${base.path}${Platform.pathSeparator}yomu_api_cache',
        );
        if (!await directory.exists()) {
          await directory.create(recursive: true);
        }
        return directory;
      } catch (_) {
        return null;
      }
    }();
  }

  Future<File?> _file(String key) async {
    final directory = await _directory();
    if (directory == null) return null;
    return File(
      '${directory.path}${Platform.pathSeparator}${_stableKey(key)}.json',
    );
  }

  Future<Map<String, dynamic>?> read(String key, Duration ttl) async {
    if (ttl <= Duration.zero) return null;

    final inMemory = _memory[key];
    if (inMemory != null) {
      if (!inMemory.isExpired(ttl)) return inMemory.data;
      _memory.remove(key);
    }

    final file = await _file(key);
    if (file == null || !await file.exists()) return null;
    try {
      final wrapper =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final savedAt =
          DateTime.tryParse(wrapper['savedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final entry = _CacheEntry(
        (wrapper['data'] as Map).cast<String, dynamic>(),
        savedAt,
      );
      if (entry.isExpired(ttl)) {
        await _delete(file);
        return null;
      }
      _memory[key] = entry;
      _trimMemory();
      return entry.data;
    } catch (_) {
      await _delete(file);
      return null;
    }
  }

  Future<void> write(String key, Map<String, dynamic> data) async {
    final entry = _CacheEntry(data, DateTime.now());
    _memory[key] = entry;
    _trimMemory();

    final file = await _file(key);
    if (file == null) return;
    try {
      await file.writeAsString(
        jsonEncode({'savedAt': entry.savedAt.toIso8601String(), 'data': data}),
      );
      if (++_writes % _pruneEveryWrites == 0) await _prune();
    } catch (_) {
      // La caché nunca debe romper la app.
    }
  }

  /// La copia en memoria es un FIFO acotado; los archivos ya se podan aparte.
  void _trimMemory() {
    if (_memory.length <= _maxEntries) return;
    final excess = _memory.length - _maxEntries;
    final keys = _memory.keys.take(excess).toList(growable: false);
    for (final key in keys) {
      _memory.remove(key);
    }
  }

  Future<void> _prune() async {
    final directory = await _directory();
    if (directory == null) return;
    try {
      final files = await directory
          .list()
          .where((entity) => entity is File)
          .cast<File>()
          .toList();
      if (files.length <= _maxEntries) return;

      final entries = <MapEntry<File, DateTime>>[];
      for (final file in files) {
        entries.add(MapEntry(file, await file.lastModified()));
      }
      entries.sort((a, b) => a.value.compareTo(b.value));

      final excess = entries.length - _maxEntries;
      for (var i = 0; i < excess; i++) {
        await _delete(entries[i].key);
      }
    } catch (_) {
      // La poda es best-effort.
    }
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } catch (_) {
      // El archivo pudo desaparecer entre la lectura y el borrado.
    }
  }

  Future<void> clear() async {
    _memory.clear();
    final directory = await _directory();
    if (directory == null) return;
    try {
      await for (final entity in directory.list()) {
        if (entity is File) await _delete(entity);
      }
    } catch (_) {
      // La caché nunca debe romper la app.
    }
  }
}

/// Nombre de archivo estable de 64 bits (dos variantes FNV-1a) para claves
/// largas. Reduce drásticamente el riesgo de colisiones.
String _stableKey(String key) {
  var first = 0x811c9dc5;
  var second = 0xcbf29ce4;
  for (final byte in utf8.encode(key)) {
    first ^= byte;
    first = (first * 0x01000193) & 0xffffffff;
    second ^= byte;
    second = (second * 0x01000193 + 0x9e3779b9) & 0xffffffff;
  }
  final left = first.toRadixString(16).padLeft(8, '0');
  final right = second.toRadixString(16).padLeft(8, '0');
  return '$left$right';
}

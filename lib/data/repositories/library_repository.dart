import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/models/manga_type.dart';
import '../models/manga.dart';
import '../models/reading_progress.dart';
import '../models/user_settings.dart';

/// Favoritos, historial y capítulos leídos guardados localmente.
class LibraryRepository {
  LibraryRepository(this._prefs);

  final SharedPreferences _prefs;

  List<Manga> loadFavorites() {
    final raw = _prefs.getStringList(AppConstants.prefsFavoritesKey) ?? [];
    return raw.map(_decodeManga).whereType<Manga>().toList(growable: true);
  }

  List<ReadingProgress> loadHistory() => _loadProgressList(
    _prefs.getStringList(AppConstants.prefsHistoryKey) ?? [],
  );

  /// Mangas movidos manualmente a la lista de vistos.
  List<ReadingProgress> loadViewed() => _loadProgressList(
    _prefs.getStringList(AppConstants.prefsViewedKey) ?? [],
  );

  List<ReadingProgress> _loadProgressList(List<String> raw) {
    final result = <ReadingProgress>[];
    for (final entry in raw) {
      try {
        result.add(
          ReadingProgress.fromStorageJson(
            jsonDecode(entry) as Map<String, dynamic>,
          ),
        );
      } catch (_) {
        // Entrada corrupta: se ignora.
      }
    }
    return result;
  }

  Map<String, Set<String>> loadReadChapters() {
    final raw = _prefs.getString(AppConstants.prefsReadChaptersKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (key, value) =>
            MapEntry(key, (value as List).map((e) => e.toString()).toSet()),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> saveFavorites(List<Manga> favorites) {
    return _prefs.setStringList(
      AppConstants.prefsFavoritesKey,
      favorites
          .map((manga) => jsonEncode(manga.toStorageJson()))
          .toList(growable: false),
    );
  }

  Future<void> saveHistory(List<ReadingProgress> history) {
    return _prefs.setStringList(
      AppConstants.prefsHistoryKey,
      history
          .map((progress) => jsonEncode(progress.toStorageJson()))
          .toList(growable: false),
    );
  }

  Future<void> saveViewed(List<ReadingProgress> viewed) {
    return _prefs.setStringList(
      AppConstants.prefsViewedKey,
      viewed
          .map((progress) => jsonEncode(progress.toStorageJson()))
          .toList(growable: false),
    );
  }

  Future<void> saveReadChapters(Map<String, Set<String>> readChapters) {
    return _prefs.setString(
      AppConstants.prefsReadChaptersKey,
      jsonEncode(
        readChapters.map((key, value) => MapEntry(key, value.toList())),
      ),
    );
  }

  /// Entradas del historial ocultas manualmente por el usuario.
  Set<String> loadHiddenHistory() {
    return (_prefs.getStringList(AppConstants.prefsHiddenHistoryKey) ?? [])
        .toSet();
  }

  Future<void> saveHiddenHistory(Set<String> keys) {
    return _prefs.setStringList(
      AppConstants.prefsHiddenHistoryKey,
      keys.toList(growable: false),
    );
  }

  /// Mangas cuyo historial completo está oculto.
  Set<String> loadHiddenMangaIds() {
    return (_prefs.getStringList(AppConstants.prefsHiddenMangaIdsKey) ?? [])
        .toSet();
  }

  Future<void> saveHiddenMangaIds(Set<String> ids) {
    return _prefs.setStringList(
      AppConstants.prefsHiddenMangaIdsKey,
      ids.toList(growable: false),
    );
  }

  /// Mangas que se ocultaron automáticamente al quedar al día. Vuelven a
  /// mostrarse cuando se detecta un capítulo nuevo.
  Set<String> loadCaughtUpMangaIds() {
    return (_prefs.getStringList(AppConstants.prefsCaughtUpMangaIdsKey) ?? [])
        .toSet();
  }

  Future<void> saveCaughtUpMangaIds(Set<String> ids) {
    return _prefs.setStringList(
      AppConstants.prefsCaughtUpMangaIdsKey,
      ids.toList(growable: false),
    );
  }

  /// Modo de lectura elegido para cada manga (horizontal o vertical).
  Map<String, ReadingMode> loadReadingModes() {
    final raw = _prefs.getString(AppConstants.prefsReadingModesKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, ReadingMode>{};
      for (final entry in decoded.entries) {
        for (final mode in ReadingMode.values) {
          if (mode.name == entry.value) {
            result[entry.key] = mode;
            break;
          }
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveReadingModes(Map<String, ReadingMode> modes) {
    return _prefs.setString(
      AppConstants.prefsReadingModesKey,
      jsonEncode(modes.map((key, value) => MapEntry(key, value.name))),
    );
  }

  /// Clasificación manual (Manga/Manhwa/Manhua) elegida por el usuario.
  Map<String, MangaType> loadMangaTypes() {
    final raw = _prefs.getString(AppConstants.prefsMangaTypesKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, MangaType>{};
      for (final entry in decoded.entries) {
        for (final type in MangaType.values) {
          if (type.name == entry.value) {
            result[entry.key] = type;
            break;
          }
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveMangaTypes(Map<String, MangaType> types) {
    return _prefs.setString(
      AppConstants.prefsMangaTypesKey,
      jsonEncode(types.map((key, value) => MapEntry(key, value.name))),
    );
  }

  /// Sección manual (+18 o General) elegida por el usuario para cada manga.
  Map<String, bool> loadAdultSections() {
    final raw = _prefs.getString(AppConstants.prefsAdultSectionsKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, bool>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is bool) result[entry.key] = value;
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveAdultSections(Map<String, bool> sections) {
    return _prefs.setString(
      AppConstants.prefsAdultSectionsKey,
      jsonEncode(sections),
    );
  }

  /// Unifica los IDs distintos que una misma obra acumuló con el tiempo.
  ///
  /// Devuelve, para cada ID sustituido, el que debe usarse. Tiene prioridad el
  /// de la lectura más reciente.
  static Map<String, String> idAliases(Iterable<String> idsByPriority) {
    final canonical = <String, String>{};
    final aliases = <String, String>{};
    for (final id in idsByPriority) {
      final known = canonical.putIfAbsent(Manga.identityKeyOf(id), () => id);
      if (known != id) aliases[id] = known;
    }
    return aliases;
  }

  Manga? _decodeManga(String raw) {
    try {
      return Manga.fromStorageJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}

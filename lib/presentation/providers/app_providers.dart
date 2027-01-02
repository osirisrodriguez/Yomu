import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/manga_titles.dart';
import '../../data/api/anilist_api.dart';
import '../../data/api/api_cache.dart';
import '../../data/api/api_client.dart';
import '../../data/api/jikan_api.dart';
import '../../data/api/mangaupdates_api.dart';
import '../../data/api/mihon_repository_api.dart';
import '../../data/metadata/metadata_provider.dart';
import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/mihon_extension.dart';
import '../../data/models/mihon_repository.dart';
import '../../data/models/reading_progress.dart';
import '../../data/models/user_settings.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/manga_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/sources/hybrid_manga_source.dart';
import '../../data/sources/mihon_host.dart';
import '../../data/sources/mihon_source.dart';
import 'local_library_provider.dart';
import '../../domain/models/manga_type.dart';
import '../../domain/sources/manga_source.dart';

/// SharedPreferences se sobreescribe en `main()` después de inicializarlo.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider no fue inicializado');
});

final apiCacheProvider = Provider<ApiCache>((ref) {
  return ApiCache();
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(sharedPreferencesProvider));
});

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository(ref.watch(sharedPreferencesProvider));
});

final settingsProvider = NotifierProvider<SettingsController, UserSettings>(
  SettingsController.new,
);

/// Controlador central de ajustes. Cada cambio se persiste de inmediato y
/// provoca que los providers que lo observan se refresquen.
class SettingsController extends Notifier<UserSettings> {
  @override
  UserSettings build() {
    return ref.watch(settingsRepositoryProvider).load();
  }

  Future<void> update(UserSettings settings) async {
    state = settings;
    await ref.read(settingsRepositoryProvider).save(settings);
  }

  /// Confirmar la mayoría de edad abre de una vez todo el contenido +18.
  Future<void> completeAgeGate({required bool confirmed}) async {
    final ratings = confirmed
        ? AppConstants.allContentRatings.toSet()
        : state.enabledRatings
              .where(AppConstants.nonAdultContentRatings.contains)
              .toSet();
    if (ratings.isEmpty) ratings.add('safe');
    await update(
      state.copyWith(
        ageGateShown: true,
        ageConfirmed: confirmed,
        adultSectionUnlocked: confirmed,
        enabledRatings: ratings,
      ),
    );
  }

  Future<void> confirmAge() => completeAgeGate(confirmed: true);

  Future<void> setAdultSectionUnlocked(bool value) async {
    if (value && !state.ageConfirmed) return;
    final ratings = {...state.enabledRatings};
    if (value) {
      ratings.addAll(AppConstants.adultContentRatings);
    }
    await update(
      state.copyWith(adultSectionUnlocked: value, enabledRatings: ratings),
    );
  }

  Future<void> setRating(String rating, bool enabled) async {
    if (!state.ageConfirmed &&
        (rating == 'erotica' || rating == 'pornographic')) {
      return;
    }
    final ratings = {...state.enabledRatings};
    if (enabled) {
      ratings.add(rating);
    } else {
      ratings.remove(rating);
    }
    if (ratings.isEmpty) ratings.add('safe');
    final hasAdultRatings = ratings.any(
      AppConstants.adultContentRatings.contains,
    );
    await update(
      state.copyWith(
        enabledRatings: ratings,
        adultSectionUnlocked: state.adultSectionUnlocked && hasAdultRatings,
      ),
    );
  }

  Future<void> setHideAdultHistory(bool value) {
    return update(state.copyWith(hideAdultHistory: value));
  }

  Future<void> setOfflineMode(bool value) {
    return update(state.copyWith(offlineMode: value));
  }

  Future<void> setChapterLanguage(String language) {
    return update(state.copyWith(chapterLanguage: language));
  }

  Future<void> setReadingMode(ReadingMode mode) {
    return update(state.copyWith(readingMode: mode));
  }

  Future<void> setChaptersAscending(bool value) {
    return update(state.copyWith(chaptersAscending: value));
  }

  Future<void> setAutoNextChapter(bool value) {
    return update(state.copyWith(autoNextChapter: value));
  }

  Future<void> setMetadataSource(MetadataSource source) {
    return update(state.copyWith(metadataSource: source));
  }
}

final libraryProvider = StateNotifierProvider<LibraryController, LibraryState>((
  ref,
) {
  final controller = LibraryController(ref.watch(libraryRepositoryProvider));
  // El progreso se guarda con un pequeño retraso: al salir de la app se
  // escribe de inmediato lo que quede pendiente.
  final listener = AppLifecycleListener(
    onInactive: controller.flushProgress,
    onPause: controller.flushProgress,
  );
  ref.onDispose(listener.dispose);
  return controller;
});

/// `true` cuando la Biblioteca debe mostrar solo los mangas ocultos.
///
/// Se alterna con doble toque en el icono Biblioteca de la barra inferior.
final libraryHiddenOnlyProvider = StateProvider<bool>((ref) => false);

/// Estado local de biblioteca: favoritos, historial y capítulos leídos.
class LibraryState {
  const LibraryState({
    this.favorites = const [],
    this.history = const [],
    this.viewed = const [],
    this.readChapters = const {},
    this.hiddenHistory = const {},
    this.hiddenMangaIds = const {},
    this.caughtUpMangaIds = const {},
    this.readingModes = const {},
    this.mangaTypes = const {},
    this.adultSections = const {},
  });

  final List<Manga> favorites;
  final List<ReadingProgress> history;

  /// Mangas que el usuario movió a la lista de vistos. Cada manga aparece una
  /// sola vez, con el último capítulo leído.
  final List<ReadingProgress> viewed;
  final Map<String, Set<String>> readChapters;

  /// Claves `mangaId:chapterId` que el usuario ocultó manualmente.
  final Set<String> hiddenHistory;

  /// Mangas ocultos por completo; sus capítulos nuevos heredan la ocultación.
  final Set<String> hiddenMangaIds;

  /// Mangas que se ocultaron automáticamente al quedar al día. No se mezclan
  /// con [hiddenMangaIds] porque deben reaparecer cuando haya un capítulo
  /// nuevo.
  final Set<String> caughtUpMangaIds;

  /// Modo de lectura elegido por manga (si difiere del predeterminado).
  final Map<String, ReadingMode> readingModes;

  /// Clasificación manual elegida por el usuario para cada manga.
  final Map<String, MangaType> mangaTypes;

  /// Sección manual elegida por el usuario: `true` = +18, `false` = General.
  /// Si no hay entrada se usa la clasificación automática del manga.
  final Map<String, bool> adultSections;

  LibraryState copyWith({
    List<Manga>? favorites,
    List<ReadingProgress>? history,
    List<ReadingProgress>? viewed,
    Map<String, Set<String>>? readChapters,
    Set<String>? hiddenHistory,
    Set<String>? hiddenMangaIds,
    Set<String>? caughtUpMangaIds,
    Map<String, ReadingMode>? readingModes,
    Map<String, MangaType>? mangaTypes,
    Map<String, bool>? adultSections,
  }) {
    return LibraryState(
      favorites: favorites ?? this.favorites,
      history: history ?? this.history,
      viewed: viewed ?? this.viewed,
      readChapters: readChapters ?? this.readChapters,
      hiddenHistory: hiddenHistory ?? this.hiddenHistory,
      hiddenMangaIds: hiddenMangaIds ?? this.hiddenMangaIds,
      caughtUpMangaIds: caughtUpMangaIds ?? this.caughtUpMangaIds,
      readingModes: readingModes ?? this.readingModes,
      mangaTypes: mangaTypes ?? this.mangaTypes,
      adultSections: adultSections ?? this.adultSections,
    );
  }

  /// ID con el que la biblioteca ya guarda la obra, si la conoce.
  String? knownIdFor(String identityKey) {
    for (final progress in history) {
      if (progress.manga.identityKey == identityKey) return progress.manga.id;
    }
    for (final progress in viewed) {
      if (progress.manga.identityKey == identityKey) return progress.manga.id;
    }
    for (final manga in favorites) {
      if (manga.identityKey == identityKey) return manga.id;
    }
    return null;
  }

  bool isFavorite(String mangaId) =>
      favorites.any((manga) => manga.id == mangaId);

  /// Comprueba si el manga ya está en favoritos aunque el ID haya cambiado
  /// entre el listado y el detalle de la extensión.
  bool isFavoriteManga(Manga manga) => favorites.any(
    (item) => item.id == manga.id || item.identityKey == manga.identityKey,
  );

  Set<String> readFor(String mangaId) =>
      readChapters[mangaId] ?? const <String>{};

  bool isHistoryHidden(String key) => hiddenHistory.contains(key);

  /// `true` si el manga quedó al día y aún no tiene capítulos nuevos.
  bool isCaughtUpHidden(String mangaId, {required bool hasNewChapters}) =>
      caughtUpMangaIds.contains(mangaId) && !hasNewChapters;

  ReadingMode? readingModeFor(String mangaId) => readingModes[mangaId];

  MangaType? mangaTypeFor(String mangaId) => mangaTypes[mangaId];

  /// Sección manual del manga, o `null` si se usa la clasificación automática.
  bool? adultSectionFor(String mangaId) => adultSections[mangaId];

  bool isViewed(String mangaId) =>
      viewed.any((progress) => progress.manga.id == mangaId);

  ReadingProgress? viewedFor(String mangaId) {
    for (final progress in viewed) {
      if (progress.manga.id == mangaId) return progress;
    }
    return null;
  }

  ReadingProgress? progressFor(String mangaId, String chapterId) {
    final key = '$mangaId:$chapterId';
    for (final progress in history) {
      if (progress.key == key) return progress;
    }
    for (final progress in viewed) {
      if (progress.key == key) return progress;
    }
    return null;
  }

  /// Mangas de la biblioteca que parecen ser la misma obra que [manga] pero
  /// provienen de otra extensión. Por defecto sólo se revisan los apartados
  /// generales (sin contenido +18).
  List<Manga> duplicatesFor(Manga manga, {bool generalOnly = true}) {
    final result = <Manga>[];
    final seen = <String>{manga.id};

    void consider(Manga candidate) {
      if (!seen.add(candidate.id)) return;
      if (generalOnly && candidate.isAdultContent) return;
      if (mangaTitlesMatch(manga, candidate)) result.add(candidate);
    }

    for (final favorite in favorites) {
      consider(favorite);
    }
    for (final progress in history) {
      consider(progress.manga);
    }
    for (final progress in viewed) {
      consider(progress.manga);
    }
    return result;
  }
}

class LibraryController extends StateNotifier<LibraryState> {
  LibraryController(this._repository) : super(_load(_repository));

  final LibraryRepository _repository;

  /// Retraso con el que se escribe el historial al pasar páginas: guardarlo
  /// entero en cada una puede trabar la lectura.
  static const Duration _progressSaveDelay = Duration(seconds: 1);
  Timer? _progressTimer;

  void _scheduleProgressSave() {
    _progressTimer ??= Timer(_progressSaveDelay, flushProgress);
  }

  /// Escribe ya el historial pendiente, si lo hay.
  Future<void> flushProgress() async {
    final timer = _progressTimer;
    if (timer == null) return;
    timer.cancel();
    _progressTimer = null;
    await _repository.saveHistory(state.history);
  }

  @override
  void dispose() {
    flushProgress();
    super.dispose();
  }

  static LibraryState _load(LibraryRepository repository) {
    final history = repository.loadHistory();
    final viewed = repository.loadViewed();
    final hiddenHistory = repository.loadHiddenHistory();
    final hiddenMangaIds = repository.loadHiddenMangaIds();
    final caughtUpMangaIds = repository.loadCaughtUpMangaIds();
    final favorites = repository.loadFavorites();
    final readChapters = repository.loadReadChapters();
    final readingModes = repository.loadReadingModes();
    final mangaTypes = repository.loadMangaTypes();
    final adultSections = repository.loadAdultSections();

    final aliases = LibraryRepository.idAliases([
      for (final progress in history) progress.manga.id,
      for (final progress in viewed) progress.manga.id,
      for (final manga in favorites) manga.id,
      ...readChapters.keys,
      ...hiddenMangaIds,
      ...caughtUpMangaIds,
      ...readingModes.keys,
      ...mangaTypes.keys,
      ...adultSections.keys,
    ]);
    if (aliases.isNotEmpty) {
      String resolve(String id) => aliases[id] ?? id;
      List<ReadingProgress> remap(List<ReadingProgress> items) {
        final keys = <String>{};
        return [
          for (final item in items)
            item.copyWith(manga: item.manga.withId(resolve(item.manga.id))),
        ].where((item) => keys.add(item.key)).toList();
      }

      Map<String, T> remapKeys<T>(Map<String, T> source) => {
        for (final entry in source.entries)
          if (aliases.containsKey(entry.key)) resolve(entry.key): entry.value,
        // Los valores del ID vigente tienen prioridad.
        for (final entry in source.entries)
          if (!aliases.containsKey(entry.key)) entry.key: entry.value,
      };

      final mergedRead = <String, Set<String>>{};
      for (final entry in readChapters.entries) {
        mergedRead
            .putIfAbsent(resolve(entry.key), () => <String>{})
            .addAll(entry.value);
      }
      final favoriteIds = <String>{};
      return LibraryState(
        favorites: [
          for (final manga in favorites) manga.withId(resolve(manga.id)),
        ].where((manga) => favoriteIds.add(manga.id)).toList(),
        history: remap(history),
        viewed: remap(viewed),
        readChapters: mergedRead,
        hiddenHistory: {
          for (final key in hiddenHistory)
            // Los IDs de Mihon no contienen ':', el separador de la clave.
            if (key.startsWith('mihon.') && key.contains(':'))
              '${resolve(key.substring(0, key.indexOf(':')))}'
                  '${key.substring(key.indexOf(':'))}'
            else
              key,
        },
        hiddenMangaIds: {
          ...hiddenMangaIds.map(resolve),
          for (final progress in [...history, ...viewed])
            if (hiddenHistory.contains(progress.key))
              resolve(progress.manga.id),
        },
        caughtUpMangaIds: caughtUpMangaIds.map(resolve).toSet(),
        readingModes: remapKeys(readingModes),
        mangaTypes: remapKeys(mangaTypes),
        adultSections: remapKeys(adultSections),
      );
    }
    // Compatibilidad con versiones anteriores, que sólo guardaban las claves
    // de cada capítulo oculto.
    for (final progress in [...history, ...viewed]) {
      if (hiddenHistory.contains(progress.key)) {
        hiddenMangaIds.add(progress.manga.id);
      }
    }
    return LibraryState(
      favorites: favorites,
      history: history,
      viewed: viewed,
      readChapters: readChapters,
      hiddenHistory: hiddenHistory,
      hiddenMangaIds: hiddenMangaIds,
      caughtUpMangaIds: caughtUpMangaIds,
      readingModes: readingModes,
      mangaTypes: mangaTypes,
      adultSections: adultSections,
    );
  }

  Future<void> toggleFavorite(Manga manga) async {
    final favorites = [...state.favorites];
    final index = favorites.indexWhere(
      (item) => item.id == manga.id || item.identityKey == manga.identityKey,
    );
    if (index >= 0) {
      favorites.removeAt(index);
    } else {
      favorites.insert(0, manga);
    }
    state = state.copyWith(favorites: favorites);
    await _repository.saveFavorites(favorites);
  }

  Future<void> removeFavorite(String mangaId) async {
    final favorites = state.favorites
        .where((manga) => manga.id != mangaId)
        .toList();
    state = state.copyWith(favorites: favorites);
    await _repository.saveFavorites(favorites);
  }

  Future<void> saveProgress(Manga manga, Chapter chapter, {int? page}) async {
    final key = '${manga.id}:${chapter.id}';
    ReadingProgress? existing;
    for (final item in state.history) {
      if (item.key == key) {
        existing = item;
        break;
      }
    }
    // Si el manga estaba oculto, el nuevo capítulo debe heredar ese estado
    // para no reaparecer en Continuar/Historial al avanzar de capítulo.
    final keepHidden = state.hiddenMangaIds.contains(manga.id);
    final hiddenChanged = keepHidden && !state.hiddenHistory.contains(key);
    final hiddenHistory = hiddenChanged
        ? ({...state.hiddenHistory}..add(key))
        : state.hiddenHistory;
    final progress = ReadingProgress(
      manga: manga,
      chapterId: chapter.id,
      chapterNumber: chapter.chapter ?? '',
      chapterTitle: chapter.displayTitle,
      language: chapter.translatedLanguage,
      readAt: DateTime.now(),
      page: page ?? existing?.page ?? 0,
    );
    final history = [
      progress,
      ...state.history.where((item) => item.key != progress.key),
    ].take(200).toList();

    final readChanged = !state.readFor(manga.id).contains(chapter.id);
    final read = readChanged
        ? _withReadChapter(state.readChapters, manga.id, chapter.id)
        : state.readChapters;
    // Volver a leer un manga lo devuelve al historial y lo saca de vistos.
    final viewed = state.viewed
        .where((item) => item.manga.id != manga.id)
        .toList(growable: false);
    final viewedChanged = viewed.length != state.viewed.length;

    ReadingProgress? latestForManga;
    for (final item in state.history) {
      if (item.manga.id == manga.id) {
        latestForManga = item;
        break;
      }
    }
    // Al leer un capítulo distinto el manga deja de estar "al día" oculto.
    final readingDifferentChapter =
        latestForManga == null || latestForManga.chapterId != chapter.id;
    final caughtUpChanged =
        readingDifferentChapter && state.caughtUpMangaIds.contains(manga.id);
    final caughtUp = caughtUpChanged
        ? ({...state.caughtUpMangaIds}..remove(manga.id))
        : state.caughtUpMangaIds;

    state = state.copyWith(
      history: history,
      readChapters: read,
      viewed: viewed,
      hiddenHistory: hiddenHistory,
      caughtUpMangaIds: caughtUp,
    );
    _scheduleProgressSave();
    if (readChanged) await _repository.saveReadChapters(read);
    if (viewedChanged) await _repository.saveViewed(viewed);
    if (hiddenChanged) await _repository.saveHiddenHistory(hiddenHistory);
    if (caughtUpChanged) {
      await _repository.saveCaughtUpMangaIds(caughtUp);
    }
  }

  Future<void> markChapterRead(String mangaId, String chapterId) async {
    if (state.readFor(mangaId).contains(chapterId)) return;
    final read = _withReadChapter(state.readChapters, mangaId, chapterId);
    state = state.copyWith(readChapters: read);
    await _repository.saveReadChapters(read);
  }

  /// Mueve el manga de [progress] a la lista de vistos. Se retiran todas sus
  /// entradas del historial, de modo que deja de aparecer en Continuar.
  Future<void> markAsViewed(ReadingProgress progress) async {
    final mangaId = progress.manga.id;
    final history = state.history
        .where((item) => item.manga.id != mangaId)
        .toList(growable: false);
    final viewed = [
      progress.copyWith(viewedAt: DateTime.now()),
      ...state.viewed.where((item) => item.manga.id != mangaId),
    ].take(200).toList(growable: false);

    final keepHidden = state.hiddenMangaIds.contains(mangaId);
    final hiddenChanged =
        keepHidden && !state.hiddenHistory.contains(progress.key);
    final hiddenHistory = hiddenChanged
        ? ({...state.hiddenHistory}..add(progress.key))
        : state.hiddenHistory;
    final caughtUpChanged = state.caughtUpMangaIds.contains(mangaId);
    final caughtUp = caughtUpChanged
        ? ({...state.caughtUpMangaIds}..remove(mangaId))
        : state.caughtUpMangaIds;

    state = state.copyWith(
      history: history,
      viewed: viewed,
      hiddenHistory: hiddenHistory,
      caughtUpMangaIds: caughtUp,
    );
    await _repository.saveHistory(history);
    await _repository.saveViewed(viewed);
    if (hiddenChanged) await _repository.saveHiddenHistory(hiddenHistory);
    if (caughtUpChanged) await _repository.saveCaughtUpMangaIds(caughtUp);
  }

  /// Oculta un manga en curso que quedó al día, sin moverlo a Vistos. Se
  /// mostrará de nuevo cuando exista un capítulo nuevo.
  Future<void> markMangaCaughtUp(String mangaId) async {
    final caughtUp = {...state.caughtUpMangaIds}..add(mangaId);
    final viewed = state.viewed
        .where((item) => item.manga.id != mangaId)
        .toList(growable: false);
    final viewedChanged = viewed.length != state.viewed.length;

    state = state.copyWith(viewed: viewed, caughtUpMangaIds: caughtUp);
    await _repository.saveCaughtUpMangaIds(caughtUp);
    if (viewedChanged) await _repository.saveViewed(viewed);
  }

  /// Mueve a vistos el manga indicado usando su última lectura registrada.
  Future<void> markMangaAsViewed(String mangaId) async {
    for (final progress in state.history) {
      if (progress.manga.id == mangaId) {
        await markAsViewed(progress);
        return;
      }
    }
  }

  /// Devuelve un manga de la lista de vistos al historial.
  Future<void> restoreViewed(String mangaId) async {
    ReadingProgress? entry;
    for (final progress in state.viewed) {
      if (progress.manga.id == mangaId) {
        entry = progress;
        break;
      }
    }
    if (entry == null) return;
    final viewedEntry = entry;

    final viewed = state.viewed
        .where((item) => item.manga.id != mangaId)
        .toList(growable: false);
    final history = [
      viewedEntry.copyWith(readAt: DateTime.now(), clearViewedAt: true),
      ...state.history.where((item) => item.key != viewedEntry.key),
    ].take(200).toList(growable: false);
    final caughtUpChanged = state.caughtUpMangaIds.contains(mangaId);
    final caughtUp = caughtUpChanged
        ? ({...state.caughtUpMangaIds}..remove(mangaId))
        : state.caughtUpMangaIds;

    state = state.copyWith(
      history: history,
      viewed: viewed,
      caughtUpMangaIds: caughtUp,
    );
    await _repository.saveHistory(history);
    await _repository.saveViewed(viewed);
    if (caughtUpChanged) await _repository.saveCaughtUpMangaIds(caughtUp);
  }

  Future<void> clearViewed() async {
    state = state.copyWith(viewed: const []);
    await _repository.saveViewed(const []);
  }

  Future<void> toggleHistoryHidden(String key) async {
    final hidden = {...state.hiddenHistory};
    if (!hidden.remove(key)) hidden.add(key);
    // Los IDs locales contienen ':', así que el manga se busca por su clave en
    // lugar de recortar el texto.
    String? mangaId;
    for (final progress in [...state.history, ...state.viewed]) {
      if (progress.key == key) {
        mangaId = progress.manga.id;
        break;
      }
    }
    final hiddenMangaIds = {...state.hiddenMangaIds};
    if (mangaId != null &&
        !hidden.any((item) => item.startsWith('$mangaId:'))) {
      hiddenMangaIds.remove(mangaId);
    }
    state = state.copyWith(
      hiddenHistory: hidden,
      hiddenMangaIds: hiddenMangaIds,
    );
    await _repository.saveHiddenHistory(hidden);
    await _repository.saveHiddenMangaIds(hiddenMangaIds);
  }

  /// Oculta o vuelve a mostrar todo el historial de un manga, incluida su
  /// entrada en la lista de vistos.
  Future<void> setMangaHistoryHidden(String mangaId, bool hidden) async {
    final keys = [...state.history, ...state.viewed]
        .where((progress) => progress.manga.id == mangaId)
        .map((progress) => progress.key);
    final updated = {...state.hiddenHistory};
    final hiddenMangaIds = {...state.hiddenMangaIds};
    final caughtUpMangaIds = {...state.caughtUpMangaIds};
    if (hidden) {
      updated.addAll(keys);
      hiddenMangaIds.add(mangaId);
    } else {
      updated.removeAll(keys);
      hiddenMangaIds.remove(mangaId);
      caughtUpMangaIds.remove(mangaId);
    }
    state = state.copyWith(
      hiddenHistory: updated,
      hiddenMangaIds: hiddenMangaIds,
      caughtUpMangaIds: caughtUpMangaIds,
    );
    await _repository.saveHiddenHistory(updated);
    await _repository.saveHiddenMangaIds(hiddenMangaIds);
    await _repository.saveCaughtUpMangaIds(caughtUpMangaIds);
  }

  Future<void> setReadingModeForManga(String mangaId, ReadingMode mode) async {
    final modes = {...state.readingModes, mangaId: mode};
    state = state.copyWith(readingModes: modes);
    await _repository.saveReadingModes(modes);
  }

  /// Asigna manualmente el tipo de un manga. `null` vuelve a la detección
  /// automática.
  Future<void> setMangaType(String mangaId, MangaType? type) async {
    final types = {...state.mangaTypes};
    if (type == null) {
      types.remove(mangaId);
    } else {
      types[mangaId] = type;
    }
    state = state.copyWith(mangaTypes: types);
    await _repository.saveMangaTypes(types);
  }

  /// Mueve manualmente un manga entre las secciones +18 y General.
  /// `null` restaura la clasificación automática.
  Future<void> setMangaAdultSection(String mangaId, bool? adult) async {
    final sections = {...state.adultSections};
    if (adult == null) {
      sections.remove(mangaId);
    } else {
      sections[mangaId] = adult;
    }
    state = state.copyWith(adultSections: sections);
    await _repository.saveAdultSections(sections);
  }

  Future<void> clearHistory() async {
    state = state.copyWith(
      history: const [],
      readChapters: const {},
      hiddenHistory: const {},
      hiddenMangaIds: const {},
      caughtUpMangaIds: const {},
    );
    await _repository.saveHistory(const []);
    await _repository.saveReadChapters(const {});
    await _repository.saveHiddenHistory(const {});
    await _repository.saveHiddenMangaIds(const {});
    await _repository.saveCaughtUpMangaIds(const {});
  }

  Map<String, Set<String>> _withReadChapter(
    Map<String, Set<String>> source,
    String mangaId,
    String chapterId,
  ) {
    final updated = <String, Set<String>>{
      for (final entry in source.entries) entry.key: {...entry.value},
    };
    updated.putIfAbsent(mangaId, () => <String>{}).add(chapterId);
    return updated;
  }
}

final _anilistClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    baseUrl: AppConstants.anilistBaseUrl,
    requestsPerSecond: AppConstants.anilistRequestsPerSecond,
    cache: ref.watch(apiCacheProvider),
  );
});

final _jikanClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    baseUrl: AppConstants.jikanBaseUrl,
    requestsPerSecond: AppConstants.jikanRequestsPerSecond,
    cache: ref.watch(apiCacheProvider),
  );
});

final _mangaUpdatesClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    baseUrl: AppConstants.mangaUpdatesBaseUrl,
    requestsPerSecond: 2,
    cache: ref.watch(apiCacheProvider),
  );
});

final mihonHostProvider = Provider<MihonHost>((ref) {
  return MihonHost();
});

final _mihonRepositoryClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    baseUrl: AppConstants.mihonRepositoryBaseUrl,
    requestsPerSecond: 2,
    cache: ref.watch(apiCacheProvider),
  );
});

final mihonRepositoryApiProvider = Provider<MihonRepositoryApi>((ref) {
  return MihonRepositoryApi(ref.watch(_mihonRepositoryClientProvider));
});

final mihonSourceProvider = Provider<MihonSource>((ref) {
  return MihonSource(
    ref.watch(mihonHostProvider),
    knownId: (key) => ref.read(libraryProvider).knownIdFor(key),
  );
});

final mihonExtensionsProvider =
    FutureProvider.autoDispose<List<MihonExtension>>((ref) {
      return ref.watch(mihonHostProvider).listExtensions();
    });

final mihonRepositoryProvider =
    FutureProvider.autoDispose<List<MihonRepositoryExtension>>((ref) {
      return ref.watch(mihonRepositoryApiProvider).fetch();
    });

/// Las extensiones instaladas son la única fuente de contenido.
final mangaSourceProvider = Provider<MangaSource>((ref) {
  return HybridMangaSource(
    mihon: ref.watch(mihonSourceProvider),
    local: ref.watch(localMangaSourceProvider),
  );
});

final anilistApiProvider = Provider<AniListApi>((ref) {
  return AniListApi(ref.watch(_anilistClientProvider));
});

final jikanApiProvider = Provider<JikanApi>((ref) {
  return JikanApi(ref.watch(_jikanClientProvider));
});

final mangaUpdatesApiProvider = Provider<MangaUpdatesApi>((ref) {
  return MangaUpdatesApi(ref.watch(_mangaUpdatesClientProvider));
});

final metadataProvider = Provider<MetadataProvider>((ref) {
  return MetadataProvider(
    anilist: ref.watch(anilistApiProvider),
    jikan: ref.watch(jikanApiProvider),
    mangaUpdates: ref.watch(mangaUpdatesApiProvider),
  );
});

final mangaRepositoryProvider = Provider<MangaRepository>((ref) {
  return MangaRepository(
    source: ref.watch(mangaSourceProvider),
    metadata: ref.watch(metadataProvider),
  );
});

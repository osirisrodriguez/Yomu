import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/api_exception.dart';
import '../../data/models/manga.dart';
import '../../data/models/mihon_filter.dart';
import '../../data/models/user_settings.dart';
import '../../domain/models/manga_search_query.dart';
import '../../domain/models/manga_type.dart';
import '../providers/app_providers.dart';

enum ExploreSection { general, adult }

/// Apartados dentro de la sección oculta +18.
enum AdultListing {
  /// Resultados de la extensión adulta (hentai).
  hentai,

  /// Mangas con marcador Yaoi/Boys Love.
  yaoi,
}

enum ExploreLanguage {
  spanish('es', 'Español'),
  english('en', 'Inglés');

  const ExploreLanguage(this.code, this.label);

  final String code;
  final String label;
}

ExploreLanguage? exploreLanguageFromCode(String? code) {
  switch (code?.trim().toLowerCase()) {
    case 'en':
    case 'en-us':
    case 'en-gb':
      return ExploreLanguage.english;
    case 'es':
    case 'es-la':
    case 'es-mx':
      return ExploreLanguage.spanish;
    default:
      return null;
  }
}

@immutable
class ExploreFilters {
  const ExploreFilters({this.title = ''});

  final String title;

  ExploreFilters copyWith({String? title}) {
    return ExploreFilters(title: title ?? this.title);
  }
}

@immutable
class ExploreState {
  const ExploreState({
    this.items = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.hasMore = true,
    this.total = 0,
    this.filters = const ExploreFilters(),
    this.sourceId = '',
    this.section = ExploreSection.general,
    this.language = ExploreLanguage.spanish,
    this.extensionFilters = const [],
    this.filtersLoading = false,
    this.filtersError,
    this.adultListing = AdultListing.hentai,
    this.typeFilter,
    this.tagFilter,
    this.availableTags = const [],
    this.tagsLoading = false,
    this.tagsError,
  });

  final List<Manga> items;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;
  final bool hasMore;
  final int total;
  final ExploreFilters filters;
  final String sourceId;
  final ExploreSection section;
  final ExploreLanguage language;
  final List<MihonFilter> extensionFilters;
  final bool filtersLoading;
  final String? filtersError;

  /// Apartado activo dentro de la sección +18.
  final AdultListing adultListing;

  /// Apartado de tipo elegido manualmente en la sección general.
  final MangaType? typeFilter;

  /// Etiqueta activa dentro de la sección +18.
  final String? tagFilter;

  /// Etiquetas disponibles entre los resultados cargados.
  final List<String> availableTags;

  /// Indica que se están cargando las etiquetas de los mangas +18.
  final bool tagsLoading;

  /// Error al cargar etiquetas de los mangas +18.
  final String? tagsError;

  bool get isYaoiListing => isAdult && adultListing == AdultListing.yaoi;

  bool get isAdult => section == ExploreSection.adult;

  bool get isMihon => sourceId.startsWith('mihon:');

  int get activeFilterCount =>
      extensionFilters.fold(0, (total, filter) => total + filter.activeCount);

  ExploreState copyWith({
    List<Manga>? items,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    bool clearError = false,
    bool? hasMore,
    int? total,
    ExploreFilters? filters,
    String? sourceId,
    ExploreLanguage? language,
    List<MihonFilter>? extensionFilters,
    bool? filtersLoading,
    String? filtersError,
    AdultListing? adultListing,
    bool clearFiltersError = false,
    MangaType? typeFilter,
    bool clearTypeFilter = false,
    String? tagFilter,
    bool clearTagFilter = false,
    List<String>? availableTags,
    bool? tagsLoading,
    String? tagsError,
    bool clearTagsError = false,
  }) {
    return ExploreState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : (error ?? this.error),
      hasMore: hasMore ?? this.hasMore,
      total: total ?? this.total,
      filters: filters ?? this.filters,
      sourceId: sourceId ?? this.sourceId,
      section: section,
      language: language ?? this.language,
      extensionFilters: extensionFilters ?? this.extensionFilters,
      filtersLoading: filtersLoading ?? this.filtersLoading,
      filtersError: clearFiltersError
          ? null
          : (filtersError ?? this.filtersError),
      adultListing: adultListing ?? this.adultListing,
      typeFilter: clearTypeFilter ? null : (typeFilter ?? this.typeFilter),
      tagFilter: clearTagFilter ? null : (tagFilter ?? this.tagFilter),
      availableTags: availableTags ?? this.availableTags,
      tagsLoading: tagsLoading ?? this.tagsLoading,
      tagsError: clearTagsError ? null : (tagsError ?? this.tagsError),
    );
  }
}

class ExploreController extends StateNotifier<ExploreState> {
  ExploreController(this._ref, {this.section = ExploreSection.general})
    : super(ExploreState(section: section)) {
    refresh();
  }

  final Ref _ref;
  final ExploreSection section;
  int _requestId = 0;
  int _tagsRequest = 0;

  /// Offset bruto de la fuente. No equivale a `state.items.length` porque las
  /// fuentes pueden descartar entradas por filtros locales.
  int _offset = 0;

  /// Siguiente página de la fuente; la indica cada resultado.
  int? _nextPage;

  /// Última página sin filtrar. Permite mover mangas entre apartados al
  /// cambiar su clasificación manual sin volver a consultar la fuente.
  List<Manga> _rawItems = const [];

  static const int _pageSize = AppConstants.defaultPageSize;

  Future<void> refresh({bool reset = true}) async {
    if (reset) _tagsRequest++;
    if (state.sourceId.isEmpty) {
      _rawItems = const [];
      state = state.copyWith(
        items: const [],
        isLoading: false,
        isLoadingMore: false,
        clearError: true,
        hasMore: false,
        total: 0,
        availableTags: const [],
        tagsLoading: false,
        clearTagsError: true,
      );
      return;
    }
    if (!reset && (state.isLoading || state.isLoadingMore || !state.hasMore)) {
      return;
    }

    final requestId = ++_requestId;
    final settings = _ref.read(settingsProvider);
    final repository = _ref.read(mangaRepositoryProvider);
    if (reset) {
      _offset = 0;
      _nextPage = null;
      _rawItems = const [];
    }

    state = state.copyWith(
      items: reset ? const [] : state.items,
      isLoading: reset,
      isLoadingMore: !reset,
      clearError: true,
      hasMore: reset ? true : state.hasMore,
      total: reset ? 0 : state.total,
      tagsLoading: reset ? false : state.tagsLoading,
      clearTagsError: reset,
    );

    try {
      final isAdult = state.isAdult;
      final offset = reset ? 0 : _offset;
      final filters = state.filters;

      final result = await repository.search(
        MangaSearchQuery(
          title: filters.title,
          contentRatings: _contentRatings(settings, adult: isAdult),
          limit: _pageSize,
          offset: offset,
          page: reset ? null : _nextPage,
          language: state.language.code,
          sourceId: state.sourceId,
          // En +18 mostramos todo lo que devuelve la extensión; las fuentes
          // Yaoi se muestran tal cual, sin filtros adicionales.
          includeAll: isAdult,
          extensionFilters: mihonFilterSelections(state.extensionFilters),
        ),
      );

      if (requestId != _requestId) return;

      final rawItems = reset
          ? result.items
          : _mergeUnique(_rawItems, result.items);
      _rawItems = rawItems;
      final items = _filterForSection(rawItems);
      _offset = offset + result.consumedCount;
      _nextPage = result.nextPage;
      state = state.copyWith(
        items: items,
        isLoading: false,
        isLoadingMore: false,
        hasMore:
            result.hasMore ??
            (result.consumedCount > 0 && items.length < result.total),
        total: result.total,
        availableTags: _collectTags(rawItems),
      );
    } catch (error) {
      if (requestId != _requestId) return;
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: friendlyErrorMessage(error),
      );
    }
  }

  Future<void> loadMore() => refresh(reset: false);

  List<String> _contentRatings(UserSettings settings, {required bool adult}) {
    if (!adult) return settings.generalContentRatings;
    return settings.effectiveContentRatings;
  }

  List<Manga> _mergeUnique(List<Manga> current, List<Manga> incoming) {
    final ids = current.map((manga) => manga.id).toSet();
    return [...current, ...incoming.where((manga) => ids.add(manga.id))];
  }

  List<Manga> _filterForSection(List<Manga> items) {
    // Las etiquetas pueden llegar después que el listado, así que el bloqueo se
    // repite aquí. Hentai y Yaoi muestran el resto de lo que da su fuente.
    final visible = items
        .where(
          (manga) =>
              !manga.hasBlockedTag && (state.isAdult || !manga.isAdultContent),
        )
        .toList(growable: false);
    final tag = state.tagFilter;
    final tagged = tag == null
        ? visible
        : visible
              .where(
                (manga) => manga.tags.any((item) => item.name.trim() == tag),
              )
              .toList(growable: false);
    final type = state.typeFilter;
    if (type == null) return tagged;
    final library = _ref.read(libraryProvider);
    return tagged
        .where(
          (manga) =>
              (library.mangaTypeFor(manga.id) ?? detectMangaType(manga)) ==
              type,
        )
        .toList(growable: false);
  }

  /// Etiquetas presentes en los resultados cargados, ordenadas por frecuencia.
  List<String> _collectTags(List<Manga> items) {
    final counts = <String, int>{};
    for (final manga in items) {
      for (final tag in manga.tags) {
        final name = tag.name.trim();
        if (name.isEmpty) continue;
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }
    final tags = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0
            ? byCount
            : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return tags.take(60).toList(growable: false);
  }

  void setTypeFilter(MangaType? type) {
    if (state.typeFilter == type) return;
    state = state.copyWith(typeFilter: type, clearTypeFilter: type == null);
    refresh();
  }

  /// Filtra localmente los resultados +18 por una etiqueta del manga.
  void setTagFilter(String? tag) {
    if (state.tagFilter == tag) return;
    state = state.copyWith(tagFilter: tag, clearTagFilter: tag == null);
    state = state.copyWith(items: _filterForSection(_rawItems));
  }

  /// Carga bajo demanda las etiquetas de los mangas +18 que no las traen en
  /// los resultados de búsqueda. Así el buscador de etiquetas puede ofrecer
  /// todas las que realmente tiene cada manga del apartado.
  Future<void> ensureTagsLoaded() async {
    if (!state.isAdult || state.tagsLoading) return;
    final missing = _rawItems
        .where((manga) => manga.tags.isEmpty)
        .take(40)
        .toList(growable: false);
    if (missing.isEmpty) {
      state = state.copyWith(availableTags: _collectTags(_rawItems));
      return;
    }

    final token = ++_tagsRequest;
    state = state.copyWith(tagsLoading: true, clearTagsError: true);
    final settings = _ref.read(settingsProvider);
    final repository = _ref.read(mangaRepositoryProvider);
    final enriched = <String, Manga>{};
    const batchSize = 4;
    for (var start = 0; start < missing.length; start += batchSize) {
      final end = start + batchSize > missing.length
          ? missing.length
          : start + batchSize;
      await Future.wait(
        missing.sublist(start, end).map((manga) async {
          try {
            final details = await repository.getDetails(
              manga.id,
              contentRatings: settings.effectiveContentRatings,
            );
            if (details.tags.isNotEmpty) enriched[manga.id] = details;
          } catch (_) {
            // La etiqueta es opcional; se ignora si la fuente falla.
          }
        }),
      );
      if (!mounted || token != _tagsRequest) return;
    }
    if (!mounted || token != _tagsRequest) return;

    if (enriched.isNotEmpty) {
      _rawItems = _rawItems
          .map((manga) => enriched[manga.id] ?? manga)
          .toList(growable: false);
    }
    state = state.copyWith(
      tagsLoading: false,
      availableTags: _collectTags(_rawItems),
      items: _filterForSection(_rawItems),
    );
  }

  /// Mueve los mangas entre apartados cuando cambia su clasificación manual.
  void reapplyTypeFilter() {
    if (state.typeFilter == null || _rawItems.isEmpty) return;
    final items = _filterForSection(_rawItems);
    state = state.copyWith(items: items);
  }

  void setAdultListing(AdultListing listing) {
    if (!state.isAdult || state.adultListing == listing) return;
    state = state.copyWith(
      adultListing: listing,
      sourceId: '',
      extensionFilters: const [],
      filtersLoading: false,
      clearFiltersError: true,
      items: const [],
      total: 0,
      hasMore: true,
      clearError: true,
      clearTypeFilter: true,
      clearTagFilter: true,
      availableTags: const [],
    );
    refresh();
  }

  void setTitle(String title) {
    if (state.filters.title == title) return;
    state = state.copyWith(filters: state.filters.copyWith(title: title));
    refresh();
  }

  Future<void> loadFilters() async {
    final sourceId = state.sourceId;
    if (!sourceId.startsWith('mihon:') || state.filtersLoading) return;
    state = state.copyWith(filtersLoading: true, clearFiltersError: true);
    try {
      final filters = await _ref.read(mihonHostProvider).getFilters(sourceId);
      if (state.sourceId != sourceId) return;
      state = state.copyWith(
        extensionFilters: withoutMihonTypeFilters(filters),
        filtersLoading: false,
        clearFiltersError: true,
      );
    } catch (error) {
      if (state.sourceId != sourceId) return;
      state = state.copyWith(
        filtersLoading: false,
        filtersError: friendlyErrorMessage(error),
      );
    }
  }

  void applyFilters(List<MihonFilter> filters) {
    state = state.copyWith(extensionFilters: filters, clearFiltersError: true);
    refresh();
  }

  void setSource(String sourceId) {
    if (state.sourceId == sourceId) return;
    state = state.copyWith(
      sourceId: sourceId,
      filters: ExploreFilters(title: state.filters.title),
      extensionFilters: const [],
      filtersLoading: false,
      clearFiltersError: true,
      items: const [],
      total: 0,
      hasMore: true,
      clearError: true,
      clearTypeFilter: true,
      clearTagFilter: true,
      availableTags: const [],
    );
    refresh();
    loadFilters();
  }

  void setLanguage(ExploreLanguage language) {
    if (state.language == language) return;
    state = state.copyWith(
      language: language,
      sourceId: '',
      extensionFilters: const [],
      filtersLoading: false,
      clearFiltersError: true,
      items: const [],
      total: 0,
      hasMore: false,
      clearError: true,
      clearTypeFilter: true,
      clearTagFilter: true,
      availableTags: const [],
    );
    refresh();
  }

  /// Aplica idioma y fuente en un solo refresco; se usa al abrir Explorar
  /// desde un acceso directo a una extensión.
  void applySelection({ExploreLanguage? language, String? sourceId}) {
    final nextLanguage = language ?? state.language;
    final nextSource = sourceId ?? state.sourceId;
    if (nextLanguage == state.language && nextSource == state.sourceId) return;
    state = state.copyWith(
      language: nextLanguage,
      sourceId: nextSource,
      filters: ExploreFilters(title: state.filters.title),
      extensionFilters: const [],
      filtersLoading: false,
      clearFiltersError: true,
      items: const [],
      total: 0,
      hasMore: true,
      clearError: true,
      clearTypeFilter: true,
      clearTagFilter: true,
      availableTags: const [],
    );
    refresh();
    loadFilters();
  }
}

final exploreControllerProvider =
    StateNotifierProvider<ExploreController, ExploreState>((ref) {
      final controller = ExploreController(ref);
      _listenToSettings(ref, controller);
      _listenToMangaTypes(ref, controller);
      return controller;
    });

final adultExploreControllerProvider =
    StateNotifierProvider<ExploreController, ExploreState>((ref) {
      final controller = ExploreController(ref, section: ExploreSection.adult);
      _listenToSettings(ref, controller);
      return controller;
    });

void _listenToMangaTypes(Ref ref, ExploreController controller) {
  ref.listen(libraryProvider, (previous, next) {
    if (previous == null) return;
    if (!mapEquals(previous.mangaTypes, next.mangaTypes)) {
      controller.reapplyTypeFilter();
    }
  });
}

void _listenToSettings(Ref ref, ExploreController controller) {
  ref.listen(settingsProvider, (previous, next) {
    if (previous == null) return;
    final changed =
        !setEquals(
          previous.effectiveContentRatings.toSet(),
          next.effectiveContentRatings.toSet(),
        ) ||
        previous.chapterLanguage != next.chapterLanguage;
    if (changed) controller.refresh();
  });
}

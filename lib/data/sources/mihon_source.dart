import 'dart:convert';

import '../../core/utils/api_exception.dart';
import '../../core/utils/json_utils.dart';
import '../../domain/models/manga_search_query.dart';
import '../../domain/sources/manga_source.dart';
import '../models/chapter.dart';
import '../models/manga.dart';
import '../models/manga_page.dart';
import '../models/manga_tag.dart';
import '../models/mihon_extension.dart';
import 'mihon_host.dart';

/// Fuente que delega en las extensiones Mihon/Tachiyomi instaladas.
///
/// El host nativo mantiene las instancias de las extensiones y devuelve JSON
/// ya normalizado; aquí sólo se adapta al modelo de Yomu.
class MihonSource implements MangaSource {
  MihonSource(this._host, {this.knownId});

  final MihonHost _host;

  /// ID con el que la biblioteca ya guarda una obra. Los IDs de las extensiones
  /// cambian cuando la fuente edita la portada o la descripción; reutilizar el
  /// conocido conserva el historial y los capítulos leídos.
  final String? Function(String identityKey)? knownId;

  /// Los resultados de búsqueda de muchas extensiones llegan sin géneros.
  /// Se cachean los detalles ya consultados para no repetir peticiones al
  /// paginar o refrescar.
  final Map<String, Future<Manga?>> _genreCache = {};

  final _detailsCache = _AsyncCache<Map<String, dynamic>>();
  final _chaptersCache = _AsyncCache<List<Map<String, dynamic>>>();

  Future<Map<String, dynamic>> _loadDetails(String mangaId) {
    return _detailsCache.fetch(mangaId, () => _host.getDetails(mangaId));
  }

  Future<List<Map<String, dynamic>>> _loadChapters(String mangaId) {
    return _chaptersCache.fetch(mangaId, () => _host.getChapters(mangaId));
  }

  /// Fuerza que la próxima lectura de detalles y capítulos vaya al host.
  void clearCaches() {
    _detailsCache.clear();
    _chaptersCache.clear();
    _genreCache.clear();
  }

  @override
  Manga? preview(String mangaId) {
    if (!mangaId.startsWith('mihon.')) return null;
    final parts = mangaId.split('.');
    if (parts.length != 4 || parts[0] != 'mihon' || parts[2] != 'm') {
      return null;
    }
    try {
      final decoded = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[3])),
      );
      final json = asMap(jsonDecode(decoded));
      final title = asString(json['t']);
      if (title.isEmpty) return null;
      return Manga(
        id: mangaId,
        title: title,
        description: asString(json['d']),
        author: asString(json['a']).isEmpty ? null : asString(json['a']),
        artist: asString(json['ar']).isEmpty ? null : asString(json['ar']),
        sourceId: 'mihon',
        coverUrl: asString(json['i']).isEmpty ? null : asString(json['i']),
      );
    } catch (_) {
      return null;
    }
  }

  /// Completa los géneros de un resultado de búsqueda cuando la extensión no
  /// los incluyó. Devuelve `null` si no se pudo consultar.
  Future<Manga?> enrichGenres(Manga manga) {
    if (manga.tags.isNotEmpty) return Future.value(manga);
    final cached = _genreCache[manga.id];
    if (cached != null) return cached;

    final future = _fetchGenres(manga);
    _genreCache[manga.id] = future;
    return future;
  }

  Future<Manga?> _fetchGenres(Manga manga) async {
    try {
      final json = await _loadDetails(manga.id);
      if (json.isEmpty) {
        _detailsCache.invalidate(manga.id);
        _genreCache.remove(manga.id);
        return null;
      }
      final enriched = _mangaFromMap(json);
      if (enriched.tags.isEmpty) return manga;
      return enriched;
    } catch (_) {
      _genreCache.remove(manga.id);
      return null;
    }
  }

  @override
  String get id => 'mihon';

  @override
  Future<MangaPageResult> search(MangaSearchQuery query) async {
    if (!query.sourceId.startsWith('mihon:')) {
      throw ApiException('Selecciona una fuente de extensión para buscar.');
    }

    final allowed = query.contentRatings.toSet();
    var currentPage = query.page ?? 1;
    var consumed = 0;
    var items = <Manga>[];
    MihonSearchPage? lastPage;

    for (var attempt = 0; attempt < 4; attempt++) {
      final result = await _host.search(
        sourceId: query.sourceId,
        query: query.title,
        page: currentPage,
        pageSize: query.limit,
        filters: query.extensionFilters,
      );
      lastPage = result;
      consumed += result.items.length;
      items = result.items
          .map((json) => _mangaFromMap(json, reuseKnownId: true))
          .where(
            (manga) =>
                (allowed.isEmpty || allowed.contains(manga.contentRating)) &&
                (query.includeAll ||
                    (query.hentaiOnly
                        ? manga.isAdultContent
                        : !manga.isAdultContent)) &&
                !manga.hasBlockedTag,
          )
          .toList(growable: false);

      // Las fuentes no conocen la etiqueta Hentai como filtro remoto. Si una
      // página completa se descarta, seguimos avanzando para no mostrar un
      // vacío falso al usuario.
      if (items.isNotEmpty || !result.hasMore || attempt == 3) break;
      currentPage++;
    }

    return MangaPageResult(
      items: items,
      total: lastPage?.total ?? 0,
      consumed: consumed,
      hasMore: lastPage?.hasMore ?? false,
      nextPage: currentPage + 1,
    );
  }

  @override
  Future<Manga> getDetails(
    String mangaId, {
    required List<String> contentRatings,
  }) async {
    final json = await _loadDetails(mangaId);
    if (json.isEmpty) {
      _detailsCache.invalidate(mangaId);
      throw ApiException('La extensión no devolvió datos del manga.');
    }
    final manga = _mangaFromMap(json);
    // Muchas fuentes sólo envían las etiquetas en el detalle.
    if (manga.hasBlockedTag) {
      throw ApiException('Este contenido está bloqueado en Yomu.');
    }
    final allowed = contentRatings.isEmpty
        ? const {'safe'}
        : contentRatings.toSet();
    if (!allowed.contains(manga.contentRating)) {
      throw ApiException(
        'Este manga no está disponible con tus filtros de contenido.',
      );
    }
    return manga;
  }

  @override
  Future<List<Chapter>> getChapters(
    String mangaId, {
    required List<String> contentRatings,
    required String language,
  }) async {
    final result = await _loadChapters(mangaId);
    final chapters = result
        .map((json) => _chapterFromMap(json, fallbackMangaId: mangaId))
        .toList(growable: false);

    final normalized = language.trim().toLowerCase();
    if (normalized.isEmpty) return chapters;

    final filtered = chapters
        .where((chapter) {
          final code = chapter.translatedLanguage.trim().toLowerCase();
          return code.isEmpty ||
              code == normalized ||
              code.startsWith('$normalized-');
        })
        .toList(growable: false);

    // Algunas extensiones declaran un idioma distinto al preferido. En ese
    // caso mostramos sus capítulos en lugar de dejar la lista vacía.
    return filtered.isEmpty ? chapters : filtered;
  }

  @override
  Future<List<MangaPage>> getPages(String chapterId) async {
    final rawPages = await _host.getPages(chapterId);
    final pages = <MangaPage>[];
    for (final raw in rawPages) {
      final url = asString(raw['url']);
      if (url.isEmpty) continue;
      final headers = asMap(raw['headers'])
          .map((key, value) => MapEntry(key, asString(value)));
      pages.add(
        MangaPage(
          index: pages.length,
          url: url,
          headers: Map.unmodifiable(headers),
        ),
      );
    }
    if (pages.isEmpty) {
      throw ApiException('La extensión no devolvió páginas para el capítulo.');
    }
    return pages;
  }

  Manga _mangaFromMap(Map<String, dynamic> json, {bool reuseKnownId = false}) {
    final rawId = asString(json['id']);
    final savedId = reuseKnownId
        ? knownId?.call(Manga.identityKeyOf(rawId))
        : null;
    final tags = asList(json['tags'])
        .map((item) {
          final tag = asMap(item);
          return MangaTag(
            id: asString(tag['id']),
            name: asString(tag['name'], 'Sin nombre'),
            group: asString(tag['group'], 'genre'),
          );
        })
        .toList(growable: false);

    final cover = asString(json['coverUrl']);
    return Manga(
      id: savedId ?? rawId,
      title: asString(json['title'], 'Sin título'),
      altTitles: asList(json['altTitles']).map((e) => e.toString()).toList(),
      description: asString(json['description']),
      author: _nullable(json['author']),
      artist: _nullable(json['artist']),
      status: asString(json['status']),
      contentRating: asString(json['contentRating'], 'safe'),
      tags: tags,
      originalLanguage: asString(json['originalLanguage']),
      availableTranslatedLanguages: asList(json['availableTranslatedLanguages'])
          .map((e) => e.toString())
          .toList(growable: false),
      sourceId: id,
      coverUrl: cover.isEmpty ? null : cover,
      coverHeaders: asMap(json['coverHeaders'])
          .map((key, value) => MapEntry(key, asString(value))),
    );
  }

  Chapter _chapterFromMap(
    Map<String, dynamic> json, {
    required String fallbackMangaId,
  }) {
    final publishedAt = asInt(json['publishAt']);
    return Chapter(
      id: asString(json['id']),
      mangaId: asString(json['mangaId'], fallbackMangaId),
      title: asString(json['title']),
      chapter: _nullable(json['chapter']),
      volume: _nullable(json['volume']),
      translatedLanguage: asString(json['translatedLanguage']),
      pages: asInt(json['pages']) ?? 0,
      publishAt: publishedAt == null || publishedAt <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(publishedAt),
      scanlationGroups: asList(json['scanlationGroups'])
          .map((e) => e.toString())
          .toList(growable: false),
    );
  }

  String? _nullable(dynamic value) {
    final text = asString(value);
    return text.isEmpty ? null : text;
  }
}

class _AsyncCacheEntry<T> {
  _AsyncCacheEntry(this.future, this.createdAt);

  final Future<T> future;
  final DateTime createdAt;
}

/// Cache TTL en memoria que tambien deduplica peticiones simultaneas.
class _AsyncCache<T> {
  _AsyncCache({this.ttl = const Duration(minutes: 10), this.maxEntries = 80});

  final Duration ttl;
  final int maxEntries;
  final Map<String, _AsyncCacheEntry<T>> _entries = {};

  Future<T> fetch(String key, Future<T> Function() load) {
    final now = DateTime.now();
    final entry = _entries[key];
    if (entry != null && now.difference(entry.createdAt) < ttl) {
      return entry.future;
    }

    final future = load();
    _entries.remove(key);
    _entries[key] = _AsyncCacheEntry<T>(future, now);
    _trim();
    future.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {
        final current = _entries[key];
        if (current != null && identical(current.future, future)) {
          _entries.remove(key);
        }
      },
    );
    return future;
  }

  void invalidate(String key) {
    _entries.remove(key);
  }

  void clear() {
    _entries.clear();
  }

  void _trim() {
    if (_entries.length <= maxEntries) return;
    final excess = _entries.length - maxEntries;
    final keys = _entries.keys.take(excess).toList(growable: false);
    for (final key in keys) {
      _entries.remove(key);
    }
  }
}

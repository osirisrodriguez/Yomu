import '../../core/utils/api_exception.dart';
import '../../domain/models/manga_search_query.dart';
import '../../domain/sources/manga_source.dart';
import '../models/chapter.dart';
import '../models/manga.dart';
import '../models/manga_page.dart';
import '../repositories/local_library_store.dart';

/// Fuente de lectura para mangas importados desde el almacenamiento local.
class LocalMangaSource implements MangaSource {
  LocalMangaSource(this._store);

  final LocalLibraryStore _store;

  @override
  String get id => 'local';

  @override
  Manga? preview(String mangaId) => _store.findLoaded(mangaId)?.manga;

  @override
  Future<MangaPageResult> search(MangaSearchQuery query) async {
    final records = await _store.records();
    final term = query.title.trim().toLowerCase();
    final matches = records
        .where(
          (record) =>
              term.isEmpty ||
              record.manga.title.toLowerCase().contains(term) ||
              record.manga.altTitles.any(
                (title) => title.toLowerCase().contains(term),
              ),
        )
        .map((record) => record.manga)
        .toList(growable: false);

    final limit = query.limit <= 0 ? matches.length : query.limit;
    final start = query.offset.clamp(0, matches.length);
    final end = (start + limit).clamp(start, matches.length);
    return MangaPageResult(
      items: matches.sublist(start, end),
      total: matches.length,
      consumed: end - start,
      hasMore: end < matches.length,
    );
  }

  @override
  Future<Manga> getDetails(
    String mangaId, {
    required List<String> contentRatings,
  }) async {
    final record = await _store.find(mangaId);
    if (record == null) {
      throw ApiException('Este manga ya no está en la biblioteca local.');
    }
    return record.manga;
  }

  @override
  Future<List<Chapter>> getChapters(
    String mangaId, {
    required List<String> contentRatings,
    required String language,
  }) async {
    final record = await _store.find(mangaId);
    if (record == null) {
      throw ApiException('Este manga ya no está en la biblioteca local.');
    }
    return record.chapters
        .map((chapter) => chapter.toChapter(record.manga.id))
        .toList(growable: false);
  }

  @override
  Future<List<MangaPage>> getPages(
    String chapterId, {
    required bool dataSaver,
  }) async {
    final record = await _store.findByChapter(chapterId);
    final chapter = record?.chapterById(chapterId);
    if (record == null || chapter == null) {
      throw ApiException('Este capítulo local ya no está disponible.');
    }
    return [
      for (var index = 0; index < chapter.pages.length; index++)
        chapter.pageAt(index),
    ];
  }
}

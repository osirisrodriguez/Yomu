import '../../domain/models/manga_search_query.dart';
import '../../domain/sources/manga_source.dart';
import '../models/chapter.dart';
import '../models/manga.dart';
import '../models/manga_page.dart';
import 'local_manga_source.dart';

/// Enruta cada petición a la fuente local o a las extensiones Mihon.
class HybridMangaSource implements MangaSource {
  HybridMangaSource({required this.mihon, required this.local});

  final MangaSource mihon;
  final LocalMangaSource local;

  bool _isLocal(String id) => id.startsWith('local:');

  @override
  String get id => 'hybrid';

  @override
  Manga? preview(String mangaId) =>
      _isLocal(mangaId) ? local.preview(mangaId) : mihon.preview(mangaId);

  @override
  Future<MangaPageResult> search(MangaSearchQuery query) {
    if (query.sourceId == 'local' || query.sourceId.startsWith('local:')) {
      return local.search(query);
    }
    return mihon.search(query);
  }

  @override
  Future<Manga> getDetails(
    String mangaId, {
    required List<String> contentRatings,
  }) {
    return _isLocal(mangaId)
        ? local.getDetails(mangaId, contentRatings: contentRatings)
        : mihon.getDetails(mangaId, contentRatings: contentRatings);
  }

  @override
  Future<List<Chapter>> getChapters(
    String mangaId, {
    required List<String> contentRatings,
    required String language,
  }) {
    return _isLocal(mangaId)
        ? local.getChapters(
            mangaId,
            contentRatings: contentRatings,
            language: language,
          )
        : mihon.getChapters(
            mangaId,
            contentRatings: contentRatings,
            language: language,
          );
  }

  @override
  Future<List<MangaPage>> getPages(
    String chapterId, {
    required bool dataSaver,
  }) {
    return _isLocal(chapterId)
        ? local.getPages(chapterId, dataSaver: dataSaver)
        : mihon.getPages(chapterId, dataSaver: dataSaver);
  }
}

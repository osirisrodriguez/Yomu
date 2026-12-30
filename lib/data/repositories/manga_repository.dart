import '../../domain/models/manga_search_query.dart';
import '../../domain/sources/manga_source.dart';
import '../metadata/metadata_provider.dart';
import '../models/chapter.dart';
import '../models/manga.dart';
import '../models/manga_page.dart';
import '../models/metadata.dart';
import '../models/user_settings.dart';

/// Fachada que combina la fuente de lectura con los metadatos extra.
class MangaRepository {
  MangaRepository({required this.source, required this.metadata});

  final MangaSource source;
  final MetadataProvider metadata;

  Future<MangaPageResult> search(MangaSearchQuery query) =>
      source.search(query);

  Manga? preview(String mangaId) => source.preview(mangaId);

  Future<Manga> getDetails(
    String mangaId, {
    required List<String> contentRatings,
  }) => source.getDetails(mangaId, contentRatings: contentRatings);

  Future<List<Chapter>> getChapters(
    String mangaId, {
    required List<String> contentRatings,
    required String language,
  }) => source.getChapters(
    mangaId,
    contentRatings: contentRatings,
    language: language,
  );

  Future<List<MangaPage>> getPages(
    String chapterId, {
    required bool dataSaver,
  }) => source.getPages(chapterId, dataSaver: dataSaver);

  Future<MangaMetadata> getMetadata(Manga manga, UserSettings settings) =>
      metadata.enrich(
        manga,
        source: settings.metadataSource,
        includeAdult: settings.includeAdultContent,
      );
}

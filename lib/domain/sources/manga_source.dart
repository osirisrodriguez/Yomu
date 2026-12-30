import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/manga_page.dart';
import '../models/manga_search_query.dart';

/// Contrato común para cualquier fuente de lectura.
///
/// Agregar una fuente nueva consiste en implementar esta interfaz y registrarla
/// en los providers de la app.
abstract class MangaSource {
  String get id;

  Future<MangaPageResult> search(MangaSearchQuery query);

  /// Datos bǭsicos disponibles sin red (por ejemplo, decodificados del ID).
  /// Permite lanzar los metadatos externos antes de que termine el detalle.
  Manga? preview(String mangaId) => null;

  Future<Manga> getDetails(
    String mangaId, {
    required List<String> contentRatings,
  });

  Future<List<Chapter>> getChapters(
    String mangaId, {
    required List<String> contentRatings,
    required String language,
  });

  Future<List<MangaPage>> getPages(String chapterId, {required bool dataSaver});
}

import 'manga.dart';

/// Página individual de un capítulo.
class MangaPage {
  const MangaPage({
    required this.index,
    required this.url,
    this.headers = const {},
  });

  final int index;
  final String url;

  /// Cabeceras adicionales exigidas por la fuente (Referer, Cookie, etc.).
  final Map<String, String> headers;
}

/// Respuesta paginada genérica de MangaDex.
class MangaPageResult {
  const MangaPageResult({
    required this.items,
    required this.total,
    this.consumed,
    this.hasMore,
    this.nextPage,
  });

  final List<Manga> items;
  final int total;

  /// Resultados brutos consumidos por la fuente antes de aplicar filtros
  /// locales. Permite paginar aunque se descarten entradas.
  final int? consumed;

  /// Indica si la fuente tiene más resultados después de esta página.
  ///
  /// Se calcula con los datos reales de paginación de cada API: depender del
  /// número de elementos filtrados localmente puede repetir la última página.
  final bool? hasMore;

  /// Siguiente página en las fuentes que paginan por número.
  final int? nextPage;

  int get consumedCount => consumed ?? items.length;
}

/// Filtros y paginación para búsquedas en cualquier fuente.
class MangaSearchQuery {
  const MangaSearchQuery({
    this.title = '',
    this.includedTagIds = const [],
    this.excludedTagIds = const [],
    this.contentRatings = const ['safe', 'suggestive'],
    this.status,
    this.originalLanguage,
    this.orderKey = 'order[followedCount]',
    this.orderDirection = 'desc',
    this.limit = 20,
    this.offset = 0,
    this.page,
    this.language = 'es',
    this.sourceId = '',
    this.hentaiOnly = false,
    this.includeAll = false,
    this.extensionFilters = const [],
  });

  final String title;
  final List<String> includedTagIds;
  final List<String> excludedTagIds;
  final List<String> contentRatings;
  final String? status;
  final String? originalLanguage;
  final String orderKey;
  final String orderDirection;
  final int limit;
  final int offset;

  /// Página pedida a las fuentes que paginan por número. Cada extensión decide
  /// cuántos resultados trae, así que no puede deducirse de [offset].
  final int? page;
  final String language;
  final String sourceId;

  /// En la sección +18 sólo se conservan mangas con la etiqueta Hentai.
  final bool hentaiOnly;

  /// Devuelve los resultados tal como los entrega la extensión, sin descartar
  /// contenido adulto ni general. Se usa en la sección +18.
  final bool includeAll;

  /// Cambios de filtros de una extensión Mihon (sólo los que no son el valor
  /// predeterminado). El host los aplica antes de buscar.
  final List<Map<String, dynamic>> extensionFilters;

  MangaSearchQuery copyWith({
    String? title,
    List<String>? includedTagIds,
    List<String>? excludedTagIds,
    List<String>? contentRatings,
    String? status,
    String? originalLanguage,
    String? orderKey,
    String? orderDirection,
    int? limit,
    int? offset,
    int? page,
    String? language,
    String? sourceId,
    bool? hentaiOnly,
    bool? includeAll,
    List<Map<String, dynamic>>? extensionFilters,
    bool clearStatus = false,
    bool clearOriginalLanguage = false,
  }) {
    return MangaSearchQuery(
      title: title ?? this.title,
      includedTagIds: includedTagIds ?? this.includedTagIds,
      excludedTagIds: excludedTagIds ?? this.excludedTagIds,
      contentRatings: contentRatings ?? this.contentRatings,
      status: clearStatus ? null : (status ?? this.status),
      originalLanguage: clearOriginalLanguage
          ? null
          : (originalLanguage ?? this.originalLanguage),
      orderKey: orderKey ?? this.orderKey,
      orderDirection: orderDirection ?? this.orderDirection,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
      page: page ?? this.page,
      language: language ?? this.language,
      sourceId: sourceId ?? this.sourceId,
      hentaiOnly: hentaiOnly ?? this.hentaiOnly,
      includeAll: includeAll ?? this.includeAll,
      extensionFilters: extensionFilters ?? this.extensionFilters,
    );
  }
}

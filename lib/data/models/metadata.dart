/// Personaje enriquecido desde AniList.
class MetadataCharacter {
  const MetadataCharacter({required this.name, this.imageUrl, this.role = ''});

  final String name;
  final String? imageUrl;
  final String role;
}

/// Recomendación de AniList.
class MetadataRecommendation {
  const MetadataRecommendation({
    required this.title,
    this.coverUrl,
    this.anilistId,
    this.malId,
  });

  final String title;
  final String? coverUrl;
  final int? anilistId;
  final int? malId;
}

/// Datos extra de AniList.
class AniListInfo {
  const AniListInfo({
    this.id,
    this.malId,
    this.score,
    this.meanScore,
    this.popularity,
    this.trending,
    this.favourites,
    this.genres = const [],
    this.characters = const [],
    this.recommendations = const [],
    this.siteUrl,
  });

  final int? id;
  final int? malId;
  final double? score;
  final double? meanScore;
  final int? popularity;
  final int? trending;
  final int? favourites;
  final List<String> genres;
  final List<MetadataCharacter> characters;
  final List<MetadataRecommendation> recommendations;
  final String? siteUrl;

  double? get bestScore => score ?? meanScore;
}

/// Reseña de MyAnimeList vía Jikan.
class JikanReview {
  const JikanReview({required this.author, this.score, this.snippet = ''});

  final String author;
  final double? score;
  final String snippet;
}

/// Datos extra de MyAnimeList vía Jikan.
class JikanInfo {
  const JikanInfo({
    this.score,
    this.rank,
    this.popularity,
    this.members,
    this.favorites,
    this.siteUrl,
    this.reviews = const [],
  });

  final double? score;
  final int? rank;
  final int? popularity;
  final int? members;
  final int? favorites;
  final String? siteUrl;
  final List<JikanReview> reviews;
}

/// Datos extra de MangaUpdates.
class MangaUpdatesInfo {
  const MangaUpdatesInfo({
    this.latestChapter,
    this.latestVolume,
    this.latestReleaseAt,
    this.groups = const [],
    this.siteUrl,
  });

  final String? latestChapter;
  final String? latestVolume;
  final DateTime? latestReleaseAt;
  final List<String> groups;
  final String? siteUrl;
}

/// Resultado agregado de todos los proveedores de metadatos.
class MangaMetadata {
  const MangaMetadata({
    this.anilist,
    this.jikan,
    this.mangaupdates,
    this.errors = const [],
  });

  final AniListInfo? anilist;
  final JikanInfo? jikan;
  final MangaUpdatesInfo? mangaupdates;

  /// Errores por proveedor que no impidieron mostrar el resto de metadatos.
  final List<String> errors;
}

import 'package:flutter/foundation.dart';

/// Constantes globales de Yomu.
class AppConstants {
  AppConstants._();

  static const String appName = 'Yomu';

  /// Identifica la app y la plataforma ante las APIs y CDNs.
  static String get userAgent =>
      'Yomu/1.0 (${defaultTargetPlatform.name}; Flutter)';

  static const String mangaDexUploadsUrl = 'https://uploads.mangadex.org';
  static const String anilistBaseUrl = 'https://graphql.anilist.co';
  static const String jikanBaseUrl = 'https://api.jikan.moe/v4';
  static const String mangaUpdatesBaseUrl = 'https://api.mangaupdates.com/v1';

  /// Índice del repositorio de extensiones de Keiyoushi para Mihon/Tachiyomi.
  static const String mihonRepositoryBaseUrl =
      'https://raw.githubusercontent.com';
  static const String mihonRepositoryPath =
      '/keiyoushi/extensions/repo/index.json';

  static const int defaultPageSize = 20;
  static const int jikanRequestsPerSecond = 3;
  static const int anilistRequestsPerSecond = 2;

  /// Clasificaciones posibles en MangaDex. La app siempre las envía de forma
  /// explícita porque, si se omite el parámetro, la API excluye `pornographic`.
  static const List<String> allContentRatings = [
    'safe',
    'suggestive',
    'erotica',
    'pornographic',
  ];

  /// Clasificaciones permitidas antes de confirmar la mayoría de edad.
  static const List<String> nonAdultContentRatings = ['safe', 'suggestive'];

  /// Clasificaciones que pertenecen a la sección oculta +18.
  static const List<String> adultContentRatings = ['erotica', 'pornographic'];

  static const Map<String, String> contentRatingLabels = {
    'safe': 'Seguro',
    'suggestive': 'Sugerente',
    'erotica': 'Erótico',
    'pornographic': 'Pornográfico',
  };

  static const List<String> chapterLanguages = [
    '',
    'es',
    'es-la',
    'en',
    'pt-br',
    'fr',
    'ja',
    'ko',
    'zh',
    'ru',
    'it',
    'de',
  ];

  static const Map<String, String> chapterLanguageLabels = {
    '': 'Todos los idiomas',
    'es': 'Español',
    'es-la': 'Español (Latinoamérica)',
    'en': 'Inglés',
    'pt-br': 'Portugués (BR)',
    'fr': 'Francés',
    'ja': 'Japonés',
    'ko': 'Coreano',
    'zh': 'Chino',
    'ru': 'Ruso',
    'it': 'Italiano',
    'de': 'Alemán',
  };

  static const Map<String, String> mangaStatusLabels = {
    'ongoing': 'En curso',
    'completed': 'Completo',
    'hiatus': 'En pausa',
    'cancelled': 'Cancelado',
  };

  static const Map<String, String> originalLanguageLabels = {
    '': 'Cualquiera',
    'ja': 'Japonés',
    'ko': 'Coreano',
    'zh': 'Chino',
    'en': 'Inglés',
    'es': 'Español',
    'fr': 'Francés',
  };

  /// Etiquetas que MangaDex usa para marcar contenido sexual con menores.
  /// Se excluyen cuando el ajuste correspondiente está activo.
  static const List<String> minorSexualTagNames = [
    'loli',
    'shota',
    'pedophilia',
    'underage',
  ];

  static const String prefsSettingsKey = 'yomu.settings.v1';
  static const String prefsFavoritesKey = 'yomu.favorites.v1';
  static const String prefsHistoryKey = 'yomu.history.v1';
  static const String prefsViewedKey = 'yomu.viewed.v1';
  static const String prefsReadChaptersKey = 'yomu.read_chapters.v1';
  static const String prefsHiddenHistoryKey = 'yomu.hidden_history.v1';
  static const String prefsHiddenMangaIdsKey = 'yomu.hidden_mangas.v1';
  static const String prefsCaughtUpMangaIdsKey = 'yomu.caught_up_mangas.v1';
  static const String prefsReadingModesKey = 'yomu.reading_modes.v1';
  static const String prefsMangaTypesKey = 'yomu.manga_types.v1';
  static const String prefsAdultSectionsKey = 'yomu.adult_sections.v1';
}

import 'dart:convert';

import '../../core/constants/app_constants.dart';
import '../../core/utils/json_utils.dart';
import 'manga_tag.dart';

/// Modelo principal de un manga proveniente de MangaDex.
class Manga {
  const Manga({
    required this.id,
    required this.title,
    this.altTitles = const [],
    this.description = '',
    this.coverFileName,
    this.author,
    this.artist,
    this.status = '',
    this.contentRating = 'safe',
    this.tags = const [],
    this.links = const {},
    this.originalLanguage = '',
    this.year,
    this.lastChapter,
    this.lastVolume,
    this.availableTranslatedLanguages = const [],
    this.updatedAt,
    this.sourceId = 'mangadex',
    this.coverUrl,
    this.coverHeaders = const {},
  });

  final String id;
  final String title;
  final List<String> altTitles;
  final String description;
  final String? coverFileName;
  final String? author;
  final String? artist;
  final String status;
  final String contentRating;
  final List<MangaTag> tags;

  /// IDs equivalentes en otras APIs, p. ej. `al`, `mal`, `mu`, `kt`.
  final Map<String, String> links;
  final String originalLanguage;
  final int? year;
  final String? lastChapter;
  final String? lastVolume;
  final List<String> availableTranslatedLanguages;
  final DateTime? updatedAt;
  final String sourceId;
  final String? coverUrl;

  /// Cabeceras necesarias para descargar la portada (Referer, cookies, etc.).
  final Map<String, String> coverHeaders;

  bool get isAtsumaru => sourceId == 'atsumaru';

  bool get isMihon => sourceId == 'mihon';

  /// Manga importado desde una carpeta o CBZ del dispositivo.
  bool get isLocal => sourceId == 'local';

  /// Clave de la fuente Mihon (`mihon:<sourceId>`) contenida en el ID.
  String? get mihonSourceKey {
    if (!id.startsWith('mihon.')) return null;
    final parts = id.split('.');
    if (parts.length < 4 || parts[2] != 'm') return null;
    if (parts[1].isEmpty) return null;
    return 'mihon:${parts[1]}';
  }

  /// Identificador estable para reconocer el mismo manga aunque su ID cambie.
  ///
  /// Los IDs de Mihon codifican datos que varían con el tiempo (portada,
  /// descripción, estado…), así que usamos la fuente y la URL de la obra, que
  /// sí permanecen constantes.
  String get identityKey => identityKeyOf(id);

  static final Map<String, String> _identityCache = {};

  static String identityKeyOf(String id) {
    if (!id.startsWith('mihon.')) return 'id:$id';
    final cached = _identityCache[id];
    if (cached != null) return cached;
    if (_identityCache.length >= 2000) _identityCache.clear();
    return _identityCache[id] = _decodeIdentity(id);
  }

  static String _decodeIdentity(String id) {
    final parts = id.split('.');
    if (parts.length < 4 || parts[2] != 'm') return 'id:$id';
    try {
      final decoded = base64Url.decode(base64Url.normalize(parts[3]));
      final json = jsonDecode(utf8.decode(decoded));
      if (json is Map) {
        final url = json['u']?.toString() ?? '';
        if (url.isNotEmpty) return '${parts[1]}|$url';
      }
    } catch (_) {
      // Si el ID no se puede decodificar, se usa el ID completo.
    }
    return 'id:$id';
  }

  /// Etiquetas de contenido sexual con menores. Se bloquean siempre.
  bool get hasBlockedTag => tags.any((tag) {
    final name = tag.name.toLowerCase();
    return AppConstants.minorSexualTagNames.any(name.contains);
  });

  /// La sección +18 usa la etiqueta Hentai como único criterio de manga.
  bool get hasHentaiTag =>
      tags.any((tag) => tag.name.toLowerCase().contains('hentai'));

  /// Yaoi se trata como +18 aunque la fuente no declare una clasificación
  /// adulta. Se revisan etiquetas, título y títulos alternativos.
  bool get hasYaoiMarker {
    bool isYaoi(String value) {
      final text = value.toLowerCase();
      return text.contains('yaoi') ||
          text.contains('boys love') ||
          text.contains("boy's love");
    }

    return tags.any((tag) => isYaoi(tag.name)) ||
        isYaoi('$title ${altTitles.join(' ')}');
  }

  /// La categoría más explícita (+18/pornográfico). Se usa para el segundo
  /// apartado de la sección oculta.
  bool get hasExplicitCategory {
    if (contentRating == 'pornographic') return true;
    const keywords = [
      'pornographic',
      'pornografia',
      'pornografía',
      'hentai',
      '+18',
      '18+',
      'xxx',
      'explicit',
      'explícito',
      'explicito',
    ];
    return tags.any((tag) {
      final name = tag.name.toLowerCase();
      return keywords.any(name.contains);
    });
  }

  bool get isAdultContent =>
      hasHentaiTag ||
      hasYaoiMarker ||
      hasExplicitCategory ||
      contentRating == 'erotica' ||
      contentRating == 'pornographic';

  /// Heurística para ordenar al final los mangas cuya portada es propensa a
  /// ser +18. No analiza la imagen: usa la clasificación y las etiquetas.
  bool get hasSensitiveCover {
    if (isAdultContent) return true;
    const keywords = [
      'adult',
      'ecchi',
      'explicit',
      'mature',
      'nsfw',
      'sexual',
      'smut',
      '18+',
    ];
    for (final tag in tags) {
      final name = tag.name.toLowerCase();
      if (keywords.any(name.contains)) return true;
    }
    return false;
  }

  String get coverUrl256 {
    if (coverUrl != null && coverUrl!.isNotEmpty) return coverUrl!;
    if (sourceId != 'mangadex') return '';
    return coverFileName == null || coverFileName!.isEmpty
        ? ''
        : '${AppConstants.mangaDexUploadsUrl}/covers/$id/$coverFileName.256.jpg';
  }

  String get coverUrl512 {
    if (coverUrl != null && coverUrl!.isNotEmpty) return coverUrl!;
    if (sourceId != 'mangadex') return '';
    return coverFileName == null || coverFileName!.isEmpty
        ? ''
        : '${AppConstants.mangaDexUploadsUrl}/covers/$id/$coverFileName.512.jpg';
  }

  String get authorOrArtist => author ?? artist ?? 'Autor desconocido';

  String get statusLabel =>
      AppConstants.mangaStatusLabels[status] ?? 'Desconocido';

  String? get anilistId => links['al'];
  String? get malId => links['mal'];
  String? get mangaUpdatesId => links['mu'];

  factory Manga.fromJson(Map<String, dynamic> json) {
    final attributes = asMap(json['attributes']);
    final relationships = asList(json['relationships']).map(asMap).toList();

    String? coverFileName;
    String? author;
    String? artist;
    for (final relationship in relationships) {
      final type = asString(relationship['type']);
      final relAttributes = asMap(relationship['attributes']);
      if (type == 'cover_art') {
        final fileName = asString(relAttributes['fileName']);
        if (fileName.isNotEmpty) coverFileName = fileName;
      } else if (type == 'author') {
        author ??= asString(relAttributes['name']);
      } else if (type == 'artist') {
        artist ??= asString(relAttributes['name']);
      }
    }

    final altTitles = <String>[];
    for (final entry in asList(attributes['altTitles'])) {
      final value = asMap(entry).values.firstOrNull;
      if (value != null && value.toString().trim().isNotEmpty) {
        altTitles.add(value.toString().trim());
      }
    }

    final links = <String, String>{};
    for (final entry in asMap(attributes['links']).entries) {
      final value = asString(entry.value);
      if (value.isNotEmpty) links[entry.key] = value;
    }

    return Manga(
      id: asString(json['id']),
      title: localizedText(attributes['title'], fallback: 'Sin título'),
      altTitles: altTitles,
      description: localizedText(attributes['description']),
      coverFileName: coverFileName,
      author: author?.isEmpty == true ? null : author,
      artist: artist?.isEmpty == true ? null : artist,
      status: asString(attributes['status']),
      contentRating: asString(attributes['contentRating'], 'safe'),
      tags: asList(attributes['tags'])
          .map((tag) => MangaTag.fromJson(asMap(tag)))
          .toList(growable: false),
      links: links,
      originalLanguage: asString(attributes['originalLanguage']),
      year: asInt(attributes['year']),
      lastChapter: asString(attributes['lastChapter']).isEmpty
          ? null
          : asString(attributes['lastChapter']),
      lastVolume: asString(attributes['lastVolume']).isEmpty
          ? null
          : asString(attributes['lastVolume']),
      availableTranslatedLanguages: asList(
        attributes['availableTranslatedLanguages'],
      ).map((e) => e.toString()).toList(growable: false),
      updatedAt: asDate(attributes['updatedAt']),
    );
  }

  Manga withId(String newId) => newId == id
      ? this
      : Manga.fromStorageJson({...toStorageJson(), 'id': newId});

  /// Subconjunto usado para guardar favoritos e historial localmente.
  Map<String, dynamic> toStorageJson() => {
    'id': id,
    'title': title,
    'altTitles': altTitles,
    'description': description,
    'coverFileName': coverFileName,
    'author': author,
    'artist': artist,
    'status': status,
    'contentRating': contentRating,
    'tags': tags.map((tag) => tag.toStorageJson()).toList(),
    'links': links,
    'originalLanguage': originalLanguage,
    'year': year,
    'lastChapter': lastChapter,
    'lastVolume': lastVolume,
    'availableTranslatedLanguages': availableTranslatedLanguages,
    'updatedAt': updatedAt?.toIso8601String(),
    'sourceId': sourceId,
    'coverUrl': coverUrl,
    'coverHeaders': coverHeaders,
  };

  factory Manga.fromStorageJson(Map<String, dynamic> json) => Manga(
    id: asString(json['id']),
    title: asString(json['title'], 'Sin título'),
    altTitles: asList(json['altTitles']).map((e) => e.toString()).toList(),
    description: asString(json['description']),
    coverFileName: asString(json['coverFileName']).isEmpty
        ? null
        : asString(json['coverFileName']),
    author: asString(json['author']).isEmpty ? null : asString(json['author']),
    artist: asString(json['artist']).isEmpty ? null : asString(json['artist']),
    status: asString(json['status']),
    contentRating: asString(json['contentRating'], 'safe'),
    tags: asList(json['tags'])
        .map((tag) => MangaTag.fromStorageJson(asMap(tag)))
        .toList(),
    links: asMap(json['links'])
        .map((key, value) => MapEntry(key, asString(value))),
    originalLanguage: asString(json['originalLanguage']),
    year: asInt(json['year']),
    lastChapter: asString(json['lastChapter']).isEmpty
        ? null
        : asString(json['lastChapter']),
    lastVolume: asString(json['lastVolume']).isEmpty
        ? null
        : asString(json['lastVolume']),
    availableTranslatedLanguages: asList(json['availableTranslatedLanguages'])
        .map((e) => e.toString())
        .toList(),
    updatedAt: asDate(json['updatedAt']),
    sourceId: asString(json['sourceId'], 'mihon'),
    coverUrl: asString(json['coverUrl']).isEmpty
        ? null
        : asString(json['coverUrl']),
    coverHeaders: asMap(json['coverHeaders'])
        .map((key, value) => MapEntry(key, asString(value))),
  );

  @override
  bool operator ==(Object other) => other is Manga && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

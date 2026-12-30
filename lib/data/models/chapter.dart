import '../../core/utils/json_utils.dart';

/// Capítulo de lectura tal como lo entrega MangaDex.
class Chapter {
  const Chapter({
    required this.id,
    required this.mangaId,
    this.title = '',
    this.chapter,
    this.volume,
    this.translatedLanguage = '',
    this.pages = 0,
    this.publishAt,
    this.scanlationGroups = const [],
    this.externalUrl,
  });

  final String id;
  final String mangaId;
  final String title;
  final String? chapter;
  final String? volume;
  final String translatedLanguage;
  final int pages;
  final DateTime? publishAt;
  final List<String> scanlationGroups;
  final String? externalUrl;

  bool get isExternal => externalUrl != null && externalUrl!.isNotEmpty;

  String get displayTitle {
    final number = chapter?.trim() ?? '';
    final cleanTitle = title.trim();
    if (number.isNotEmpty && cleanTitle.isNotEmpty) {
      return 'Cap. $number · $cleanTitle';
    }
    if (number.isNotEmpty) return 'Cap. $number';
    if (cleanTitle.isNotEmpty) return cleanTitle;
    return 'Capítulo';
  }

  String get languageLabel => translatedLanguage.toUpperCase();

  factory Chapter.fromJson(
    Map<String, dynamic> json, {
    required String mangaId,
  }) {
    final attributes = asMap(json['attributes']);
    final groups = <String>[];
    for (final relationship in asList(json['relationships'])) {
      final rel = asMap(relationship);
      if (asString(rel['type']) == 'scanlation_group') {
        final name = asString(asMap(rel['attributes'])['name']);
        if (name.isNotEmpty) groups.add(name);
      }
    }
    final chapter = asString(attributes['chapter']).trim();
    final volume = asString(attributes['volume']).trim();
    final external = asString(attributes['externalUrl']).trim();

    return Chapter(
      id: asString(json['id']),
      mangaId: mangaId,
      title: asString(attributes['title']),
      chapter: chapter.isEmpty ? null : chapter,
      volume: volume.isEmpty ? null : volume,
      translatedLanguage: asString(attributes['translatedLanguage']),
      pages: asInt(attributes['pages']) ?? 0,
      publishAt: asDate(attributes['publishAt']),
      scanlationGroups: groups,
      externalUrl: external.isEmpty ? null : external,
    );
  }
}

import '../../data/models/manga.dart';

/// Clasificación del formato de un manga.
enum MangaType {
  manga('Manga'),
  manhwa('Manhwa'),
  manhua('Manhua');

  const MangaType(this.label);

  final String label;
}

/// Deduce el tipo a partir del idioma original y las etiquetas de la fuente.
MangaType? detectMangaType(Manga manga) {
  final language = manga.originalLanguage.toLowerCase();
  final tags = manga.tags.map((tag) => tag.name.toLowerCase()).toList();

  bool hasTag(String value) => tags.any((tag) => tag.contains(value));

  if (language == 'ko' || hasTag('manhwa')) return MangaType.manhwa;
  if (language == 'zh' || hasTag('manhua')) return MangaType.manhua;
  if (language == 'ja' || hasTag('manga')) return MangaType.manga;
  return null;
}

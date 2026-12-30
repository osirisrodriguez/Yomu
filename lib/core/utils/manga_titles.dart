import '../../data/models/manga.dart';

final RegExp _ignoredCharacters = RegExp(
  r'''[\s\-_.,:;!?¡¿'"’“”()\[\]{}·/\\|~+&]+''',
);

/// Normaliza un título para comparar mangas de distintas extensiones.
String normalizeMangaTitle(String value) =>
    value.toLowerCase().replaceAll(_ignoredCharacters, '').trim();

Set<String> _normalizedTitles(Manga manga) {
  final titles = <String>{
    for (final value in [manga.title, ...manga.altTitles])
      if (normalizeMangaTitle(value).length >= 3) normalizeMangaTitle(value),
  };
  return titles;
}

/// Dos mangas representan la misma obra cuando comparten título (o alguno de
/// sus títulos alternativos). No compara el ID porque cada extensión genera el
/// suyo, aunque el manga sea el mismo.
bool mangaTitlesMatch(Manga a, Manga b) {
  if (a.id == b.id) return false;
  final aTitles = _normalizedTitles(a);
  if (aTitles.isEmpty) return false;
  return _normalizedTitles(b).any(aTitles.contains);
}

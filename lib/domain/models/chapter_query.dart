/// Clave para pedir capítulos de un manga en un idioma concreto.
class ChapterQuery {
  const ChapterQuery({required this.mangaId, required this.language});

  final String mangaId;
  final String language;

  @override
  bool operator ==(Object other) =>
      other is ChapterQuery &&
      other.mangaId == mangaId &&
      other.language == language;

  @override
  int get hashCode => Object.hash(mangaId, language);
}

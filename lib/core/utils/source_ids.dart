const String atsumaruMangaPrefix = 'atsu_';
const String mihonIdPrefix = 'mihon.';
const String _chapterSeparator = '~';

bool isAtsumaruId(String value) => value.startsWith(atsumaruMangaPrefix);

bool isMihonId(String value) => value.startsWith(mihonIdPrefix);

String atsumaruMangaId(String rawId) {
  if (isAtsumaruId(rawId)) return rawId;
  return '$atsumaruMangaPrefix$rawId';
}

String rawAtsumaruMangaId(String id) {
  if (!isAtsumaruId(id)) return id;
  return id.substring(atsumaruMangaPrefix.length);
}

String atsumaruChapterId(String mangaId, String chapterId) {
  final rawMangaId = rawAtsumaruMangaId(mangaId);
  return '${atsumaruMangaId(rawMangaId)}$_chapterSeparator$chapterId';
}

class AtsumaruChapterRef {
  const AtsumaruChapterRef({required this.mangaId, required this.chapterId});

  final String mangaId;
  final String chapterId;
}

AtsumaruChapterRef? parseAtsumaruChapterId(String id) {
  if (!isAtsumaruId(id)) return null;
  final separator = id.indexOf(_chapterSeparator);
  if (separator <= 0 || separator >= id.length - 1) return null;
  final mangaId = id.substring(atsumaruMangaPrefix.length, separator);
  final chapterId = id.substring(separator + 1);
  if (mangaId.isEmpty || chapterId.isEmpty) return null;
  return AtsumaruChapterRef(mangaId: mangaId, chapterId: chapterId);
}

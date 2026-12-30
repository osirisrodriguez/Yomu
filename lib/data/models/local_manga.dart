import '../../core/utils/json_utils.dart';
import 'chapter.dart';
import 'manga.dart';
import 'manga_page.dart';

/// Capítulo importado desde una carpeta o un CBZ.
class LocalChapterRecord {
  const LocalChapterRecord({
    required this.id,
    required this.title,
    required this.pages,
    this.number,
  });

  final String id;
  final String title;
  final String? number;

  /// Rutas absolutas de las imágenes en formato `file://`.
  final List<String> pages;

  Chapter toChapter(String mangaId) => Chapter(
    id: id,
    mangaId: mangaId,
    title: title,
    chapter: number,
    translatedLanguage: '',
    pages: pages.length,
  );

  MangaPage pageAt(int index) => MangaPage(index: index, url: pages[index]);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'number': number,
    'pages': pages,
  };

  factory LocalChapterRecord.fromJson(Map<String, dynamic> json) {
    return LocalChapterRecord(
      id: asString(json['id']),
      title: asString(json['title']),
      number: asString(json['number']).isEmpty
          ? null
          : asString(json['number']),
      pages: asList(json['pages']).map((e) => e.toString()).toList(),
    );
  }
}

/// Manga completo leído desde el almacenamiento local.
class LocalMangaRecord {
  const LocalMangaRecord({
    required this.manga,
    required this.directory,
    required this.chapters,
    required this.importedAt,
    this.sizeBytes = 0,
  });

  final Manga manga;

  /// Carpeta raíz del manga dentro del almacenamiento privado de la app.
  final String directory;
  final List<LocalChapterRecord> chapters;
  final DateTime importedAt;
  final int sizeBytes;

  LocalChapterRecord? chapterById(String chapterId) {
    for (final chapter in chapters) {
      if (chapter.id == chapterId) return chapter;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'manga': manga.toStorageJson(),
    'directory': directory,
    'chapters': chapters.map((chapter) => chapter.toJson()).toList(),
    'importedAt': importedAt.toIso8601String(),
    'sizeBytes': sizeBytes,
  };

  factory LocalMangaRecord.fromJson(Map<String, dynamic> json) {
    return LocalMangaRecord(
      manga: Manga.fromStorageJson(asMap(json['manga'])),
      directory: asString(json['directory']),
      chapters: asList(json['chapters'])
          .map((item) => LocalChapterRecord.fromJson(asMap(item)))
          .toList(growable: false),
      importedAt:
          DateTime.tryParse(asString(json['importedAt'])) ?? DateTime.now(),
      sizeBytes: asInt(json['sizeBytes']) ?? 0,
    );
  }
}

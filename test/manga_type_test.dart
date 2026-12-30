import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/models/manga_tag.dart';
import 'package:yomu/domain/models/manga_type.dart';

void main() {
  group('Detección automática de tipo', () {
    Manga manga({String language = '', List<MangaTag> tags = const []}) {
      return Manga(
        id: 'manga-1',
        title: 'Prueba',
        originalLanguage: language,
        tags: tags,
      );
    }

    const manhwaTag = MangaTag(id: '1', name: 'Manhwa', group: 'genre');
    const manhuaTag = MangaTag(id: '2', name: 'Manhua', group: 'genre');
    const mangaTag = MangaTag(id: '3', name: 'Manga', group: 'genre');

    test('usa el idioma original', () {
      expect(detectMangaType(manga(language: 'ja')), MangaType.manga);
      expect(detectMangaType(manga(language: 'ko')), MangaType.manhwa);
      expect(detectMangaType(manga(language: 'zh')), MangaType.manhua);
    });

    test('usa las etiquetas cuando falta el idioma', () {
      expect(detectMangaType(manga(tags: [mangaTag])), MangaType.manga);
      expect(detectMangaType(manga(tags: [manhwaTag])), MangaType.manhwa);
      expect(detectMangaType(manga(tags: [manhuaTag])), MangaType.manhua);
    });

    test('prioriza Manhwa/Manhua sobre una etiqueta Manga genérica', () {
      expect(
        detectMangaType(manga(tags: [mangaTag, manhwaTag])),
        MangaType.manhwa,
      );
      expect(
        detectMangaType(manga(tags: [mangaTag, manhuaTag])),
        MangaType.manhua,
      );
    });

    test('devuelve null cuando no hay información suficiente', () {
      expect(detectMangaType(manga()), isNull);
    });
  });
}

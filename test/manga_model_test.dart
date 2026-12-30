import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/models/manga_tag.dart';

void main() {
  group('Manga', () {
    test('conserva la fuente y la portada externa al guardarse', () {
      const manga = Manga(
        id: 'atsu_oZOG5',
        title: 'Solo Leveling',
        sourceId: 'atsumaru',
        coverUrl: 'https://cdn.atsu.moe/static/posters/portada.jpg',
      );

      final restored = Manga.fromStorageJson(manga.toStorageJson());

      expect(restored.id, 'atsu_oZOG5');
      expect(restored.sourceId, 'atsumaru');
      expect(restored.isAtsumaru, isTrue);
      expect(restored.coverUrl, manga.coverUrl);
      expect(restored.coverUrl256, manga.coverUrl);
      expect(restored.coverUrl512, manga.coverUrl);
    });

    test('marca las portadas +18 por clasificación o etiquetas', () {
      const adult = Manga(
        id: '1',
        title: 'Adulto',
        contentRating: 'pornographic',
      );
      const ecchi = Manga(
        id: '2',
        title: 'Ecchi',
        tags: [MangaTag(id: 'e', name: 'Ecchi', group: 'genre')],
      );
      const yaoi = Manga(
        id: '3',
        title: 'Historia',
        tags: [MangaTag(id: 'y', name: 'Yaoi', group: 'genre')],
      );
      const yaoiTitle = Manga(id: '4', title: 'Yaoi: Historia');
      const boysLove = Manga(
        id: '5',
        title: 'Historia',
        tags: [MangaTag(id: 'b', name: 'Boys Love', group: 'genre')],
      );
      const safe = Manga(
        id: '6',
        title: 'Acción',
        tags: [MangaTag(id: 'a', name: 'Action', group: 'genre')],
      );

      expect(adult.hasSensitiveCover, isTrue);
      expect(ecchi.hasSensitiveCover, isTrue);
      expect(yaoi.isAdultContent, isTrue);
      expect(yaoi.hasSensitiveCover, isTrue);
      expect(yaoiTitle.isAdultContent, isTrue);
      expect(boysLove.isAdultContent, isTrue);
      expect(safe.hasSensitiveCover, isFalse);
    });

    test('usa MangaDex cuando no hay portada externa', () {
      const manga = Manga(
        id: '5cf1b8a0-0000-0000-0000-000000000000',
        title: 'Ejemplo',
        coverFileName: 'portada.jpg',
      );

      expect(manga.sourceId, 'mangadex');
      expect(manga.isAtsumaru, isFalse);
      expect(
        manga.coverUrl256,
        'https://uploads.mangadex.org/covers/'
        '5cf1b8a0-0000-0000-0000-000000000000/portada.jpg.256.jpg',
      );
    });
  });
}

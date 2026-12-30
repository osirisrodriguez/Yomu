import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/core/utils/manga_titles.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/presentation/providers/app_providers.dart';

void main() {
  group('Títulos de manga', () {
    Manga manga(String id, String title, {List<String> altTitles = const []}) {
      return Manga(id: id, title: title, altTitles: altTitles);
    }

    test('normaliza mayúsculas, espacios y puntuación', () {
      expect(
        normalizeMangaTitle('  Solo Leveling: ¡Vol. 2! '),
        'sololevelingvol2',
      );
    });

    test('detecta la misma obra en dos extensiones distintas', () {
      expect(
        mangaTitlesMatch(
          manga('mihon.1.m.aaa', 'Solo Leveling'),
          manga('mihon.2.m.bbb', 'solo-leveling'),
        ),
        isTrue,
      );
    });

    test('detecta coincidencias por títulos alternativos', () {
      expect(
        mangaTitlesMatch(
          manga('mihon.1.m.aaa', 'Título en español'),
          manga(
            'mihon.2.m.bbb',
            'English Title',
            altTitles: ['Título en Español'],
          ),
        ),
        isTrue,
      );
    });

    test('no considera duplicado el mismo manga', () {
      expect(
        mangaTitlesMatch(
          manga('mihon.1.m.aaa', 'Solo Leveling'),
          manga('mihon.1.m.aaa', 'Solo Leveling'),
        ),
        isFalse,
      );
    });
  });

  group('Duplicados en la biblioteca', () {
    Manga manga(String id, String title) => Manga(id: id, title: title);

    test('encuentra el manga guardado desde otra extensión', () {
      final state = LibraryState(
        favorites: [manga('mihon.1.m.aaa', 'Solo Leveling')],
      );

      final duplicates = state.duplicatesFor(
        manga('mihon.2.m.bbb', 'Solo Leveling'),
      );

      expect(duplicates, hasLength(1));
      expect(duplicates.first.id, 'mihon.1.m.aaa');
    });

    test('no mezcla contenido adulto con la sección general', () {
      final state = LibraryState(
        favorites: [
          Manga(
            id: 'mihon.1.m.aaa',
            title: 'Solo Leveling',
            contentRating: 'pornographic',
          ),
        ],
      );

      expect(
        state.duplicatesFor(manga('mihon.2.m.bbb', 'Solo Leveling')),
        isEmpty,
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/core/utils/chapter_order.dart';
import 'package:yomu/data/models/chapter.dart';

void main() {
  group('Orden de capítulos', () {
    Chapter chapter(String? number, {String id = ''}) {
      return Chapter(
        id: id.isEmpty ? 'chapter-$number' : id,
        mangaId: 'manga-1',
        chapter: number,
      );
    }

    test('ordena por número y no por el orden que entrega la extensión', () {
      final chapters = [
        chapter('10'),
        chapter('2'),
        chapter('1.5'),
        chapter('1'),
      ];

      final ordered = sortChapters(chapters);

      expect(ordered.map((item) => item.chapter), ['1', '1.5', '2', '10']);
    });

    test('puede devolver el orden descendente', () {
      final ordered = sortChapters([
        chapter('1'),
        chapter('2'),
        chapter('3'),
      ], ascending: false);

      expect(ordered.map((item) => item.chapter), ['3', '2', '1']);
    });

    test('usa el título cuando falta el número', () {
      final chapters = [
        const Chapter(id: 'b', mangaId: 'manga-1', title: 'Capítulo 4'),
        const Chapter(id: 'a', mangaId: 'manga-1', title: 'Capítulo 2'),
      ];

      final ordered = sortChapters(chapters);

      expect(ordered.map((item) => item.id), ['a', 'b']);
    });

    test('prioriza la etiqueta de capítulo sobre otros números del título', () {
      const chapter = Chapter(
        id: 'a',
        mangaId: 'manga-1',
        title: 'Vol. 2 Chapter 10',
      );

      expect(chapterNumberValue(chapter), 10);
    });

    test(
      'encuentra el siguiente aunque la extensión entregue orden inverso',
      () {
        final chapters = [
          chapter('5'),
          chapter('4'),
          chapter('3'),
          chapter('2'),
        ];
        final current = chapters[1];

        final neighbors = chapterNeighbors(chapters, current);

        expect(neighbors.previous?.chapter, '3');
        expect(neighbors.next?.chapter, '5');
      },
    );

    test('no regresa al capítulo anterior al llegar al último', () {
      final chapters = [chapter('3'), chapter('4'), chapter('5')];

      final neighbors = chapterNeighbors(chapters, chapters[2]);

      expect(neighbors.previous?.chapter, '4');
      expect(neighbors.next, isNull);
    });

    test('continúa con un capítulo extra sin número', () {
      final chapters = [
        chapter('5'),
        const Chapter(id: 'extra', mangaId: 'manga-1', title: 'Extra'),
      ];

      final neighbors = chapterNeighbors(chapters, chapters[0]);

      expect(neighbors.next?.id, 'extra');
    });

    test('usa el orden de la lista cuando no hay números', () {
      final chapters = [
        const Chapter(id: 'a', mangaId: 'manga-1'),
        const Chapter(id: 'b', mangaId: 'manga-1'),
        const Chapter(id: 'c', mangaId: 'manga-1'),
      ];

      final neighbors = chapterNeighbors(chapters, chapters[1]);

      expect(neighbors.previous?.id, 'a');
      expect(neighbors.next?.id, 'c');
    });
  });
}

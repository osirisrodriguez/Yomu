import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/core/utils/source_ids.dart';

void main() {
  group('IDs de Atsumaru', () {
    test('prefija el id del manga y evita duplicar el prefijo', () {
      expect(atsumaruMangaId('oZOG5'), 'atsu_oZOG5');
      expect(atsumaruMangaId('atsu_oZOG5'), 'atsu_oZOG5');
      expect(rawAtsumaruMangaId('atsu_oZOG5'), 'oZOG5');
      expect(rawAtsumaruMangaId('oZOG5'), 'oZOG5');
    });

    test('codifica y decodifica el id del capítulo', () {
      final chapterId = atsumaruChapterId('oZOG5', 'Lm6ag');
      expect(chapterId, 'atsu_oZOG5~Lm6ag');

      final reference = parseAtsumaruChapterId(chapterId);
      expect(reference, isNotNull);
      expect(reference!.mangaId, 'oZOG5');
      expect(reference.chapterId, 'Lm6ag');
    });

    test('rechaza ids que no pertenecen a Atsumaru', () {
      expect(isAtsumaruId('5cf1b8a0-0000-0000-0000-000000000000'), isFalse);
      expect(parseAtsumaruChapterId('oZOG5~Lm6ag'), isNull);
      expect(parseAtsumaruChapterId('atsu_oZOG5'), isNull);
    });
  });
}

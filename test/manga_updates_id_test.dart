import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/core/utils/manga_updates_id.dart';

void main() {
  test('decodifica el slug base36 de MangaUpdates', () {
    expect(resolveMangaUpdatesSeriesId('y10mhma'), '74072114866');
    expect(resolveMangaUpdatesSeriesId('6djuhw7'), '13880089879');
  });

  test('acepta la URL completa y el identificador numérico', () {
    expect(
      resolveMangaUpdatesSeriesId(
        'https://www.mangaupdates.com/series/y10mhma/berserk-of-gluttony',
      ),
      '74072114866',
    );
    expect(resolveMangaUpdatesSeriesId('74072114866'), '74072114866');
  });

  test('rechaza identificadores inválidos', () {
    expect(resolveMangaUpdatesSeriesId(''), isNull);
    expect(resolveMangaUpdatesSeriesId('no-es-base36!'), isNull);
  });
}

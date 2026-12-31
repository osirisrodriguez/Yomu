import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/core/utils/chapter_file_name.dart';

void main() {
  const cases = {
    'Naruto - Cap. 12 [Fansub]': ('Naruto', '12'),
    'Naruto_Capítulo_012': ('Naruto', '012'),
    'One Piece 1101': ('One Piece', '1101'),
    'One Piece Vol. 3 Ch 25.5': ('One Piece', '25.5'),
    'Berserk Tomo 02 (Panini)': ('Berserk', '02'),
    '@canal_manga Bleach #45': ('Bleach', '45'),
    'Solo Leveling c179 (1)': ('Solo Leveling', '179'),
    'Kimetsu no Yaiba 205 FINAL': ('Kimetsu no Yaiba', '205'),
    '20th Century Boys 05': ('20th Century Boys', '05'),
    'Capitulo 01': ('', '01'),
    '001': ('', '001'),
    '01 - El comienzo': ('', '01'),
    'Uzumaki': ('Uzumaki', null),
    'Acción total 3': ('Acción total', '3'),
  };
  for (final MapEntry(key: name, value: expected) in cases.entries) {
    test('interpreta "$name"', () {
      final parsed = ChapterFileName.parse(name);
      expect((parsed.series, parsed.number), expected);
    });
  }

  test('agrupa variantes del mismo título', () {
    expect(
      ChapterFileName.parse('Acción-Total cap 1').seriesKey,
      ChapterFileName.parse('accion total 2').seriesKey,
    );
  });

  test('reconoce el mismo capítulo con otro nombre', () {
    String key(String name) => ChapterFileName.parse(name).chapterKey;
    for (final same in [
      'Naruto Cap. 09 [Fansub]',
      'Naruto_9',
      'Naruto #9 (1)',
    ]) {
      expect(key(same), key('Naruto Capítulo 9'), reason: same);
    }
    for (final other in [
      'Naruto Cap 9.5',
      'Naruto Cap 9 parte 2',
      'Naruto Cap 9 (parte 2)',
      'Naruto Tomo 9',
      'Naruto Tomo 2 Cap 9',
      'Naruto 9-10',
      'Naruto 90',
    ]) {
      expect(key(other), isNot(key('Naruto Capítulo 9')), reason: other);
    }
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/data/api/mihon_repository_api.dart';

Map<String, dynamic> _entry({
  required String name,
  required String pkgName,
  required String language,
  String versionName = '1.6.0',
  int versionCode = 106000,
  String contentWarning = 'CONTENT_WARNING_SAFE',
}) {
  return {
    'name': name,
    'packageName': pkgName,
    'resources': {
      'apkUrl': 'https://example.com/$pkgName.apk',
      'iconUrl': 'https://example.com/$pkgName.png',
    },
    'versionName': versionName,
    'versionCode': '$versionCode',
    'contentWarning': contentWarning,
    'sources': [
      {
        'id': '1',
        'name': name,
        'language': language,
        'homeUrl': 'https://example.com',
      },
    ],
  };
}

void main() {
  test('parsea el índice completo del repositorio', () {
    final extensions = parseMihonRepositoryIndex({
      'extensionList': {
        'extensions': [
          _entry(
            name: 'Mangasushi',
            pkgName: 'eu.kanade.tachiyomi.extension.en.mangasushi',
            language: 'en',
            versionName: '1.6.62',
            versionCode: 106062,
          ),
        ],
      },
    });

    expect(extensions, hasLength(1));
    final extension = extensions.single;
    expect(extension.name, 'Mangasushi');
    expect(extension.versionLabel, 'v1.6.62');
    expect(extension.sources.single.language, 'en');
    expect(extension.hasEnglish, isTrue);
    expect(extension.hasSpanish, isFalse);
    expect(extension.isAdult, isFalse);
  });

  test('acepta la variante mínima en forma de lista', () {
    final extensions = parseMihonRepositoryIndex([
      _entry(
        name: 'AchyManga',
        pkgName: 'eu.kanade.tachiyomi.extension.all.achymanga',
        language: 'es',
      ),
    ]);

    expect(extensions, hasLength(1));
    expect(extensions.single.hasSpanish, isTrue);
  });

  test('detecta extensiones adultas por aviso o por nombre', () {
    final byWarning = parseMihonRepositoryIndex([
      _entry(
        name: 'Extensión mixta',
        pkgName: 'eu.kanade.tachiyomi.extension.all.mixed',
        language: 'all',
        contentWarning: 'CONTENT_WARNING_NSFW',
      ),
      _entry(
        name: 'NHentai',
        pkgName: 'eu.kanade.tachiyomi.extension.all.nhentai',
        language: 'en',
      ),
    ]);

    expect(byWarning.every((extension) => extension.isAdult), isTrue);
  });

  test('busca por nombre, paquete y fuentes', () {
    final extension = parseMihonRepositoryIndex([
      _entry(
        name: 'Mangasushi',
        pkgName: 'eu.kanade.tachiyomi.extension.en.mangasushi',
        language: 'en',
      ),
    ]).single;

    expect(extension.matches('mangasushi'), isTrue);
    expect(extension.matches('extension.en'), isTrue);
    expect(extension.matches('example.com'), isTrue);
    expect(extension.matches('no-existe'), isFalse);
  });
}

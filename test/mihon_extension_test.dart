import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/data/models/mihon_extension.dart';

void main() {
  group('Clasificación de extensiones Mihon', () {
    const source = MihonSourceInfo(
      id: 1,
      name: 'Manga',
      language: 'en',
      supportsLatest: false,
    );

    test('usa el flag nsfw del manifiesto', () {
      const extension = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.example',
        name: 'Example',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
        nsfw: true,
      );

      expect(extension.isAdult, isTrue);
      expect(isAdultMihonSource(extension, source), isTrue);
    });

    test('detecta extensiones adultas por nombre cuando falta el flag', () {
      const extension = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.hentai',
        name: 'Hentai Source',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
      );

      expect(extension.isAdult, isTrue);
      expect(isAdultMihonSource(extension, source), isTrue);
    });

    test('mantiene las extensiones generales fuera de la sección +18', () {
      const extension = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.mangadex',
        name: 'MangaDex',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
      );

      expect(extension.isAdult, isFalse);
      expect(isAdultMihonSource(extension, source), isFalse);
    });

    test('lee nsfw desde el JSON del host', () {
      final extension = MihonExtension.fromMap({
        'pkgName': 'eu.kanade.tachiyomi.extension.en.example',
        'name': 'Example',
        'versionName': '1.0',
        'versionCode': 1,
        'nsfw': true,
        'sources': [
          {'id': 1, 'name': 'Manga', 'lang': 'en', 'supportsLatest': false},
        ],
      });

      expect(extension.nsfw, isTrue);
      expect(extension.isAdult, isTrue);
    });

    test('sólo mueve a +18 las fuentes hentai', () {
      const hentai = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.nhentai',
        name: 'NHentai',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
        nsfw: true,
      );
      const adultButNotHentai = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.adult',
        name: 'Adult Source',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
        nsfw: true,
      );

      expect(isAdultOnlyMihonSource(hentai, source), isTrue);
      expect(isAdultOnlyMihonSource(adultButNotHentai, source), isFalse);
      expect(isHentaiMihonSource(hentai, source), isTrue);
      expect(isHentaiMihonSource(adultButNotHentai, source), isFalse);
      expect(adultButNotHentai.isAdult, isTrue);
    });

    test('ManhwaWeb no aparece en Todo +18 aunque sea nsfw', () {
      const extension = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.es.manhwaweb',
        name: 'ManhwaWeb',
        versionName: '1.6.16',
        versionCode: 11616,
        sources: [source],
        nsfw: true,
      );

      expect(extension.isAdult, isTrue);
      expect(isAdultMihonSource(extension, source), isTrue);
      expect(isHentaiMihonSource(extension, source), isFalse);
      expect(isYaoiMihonSource(extension, source), isFalse);
    });

    test('mueve las fuentes Yaoi a +18', () {
      const yaoi = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.yaoi',
        name: 'Yaoi',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
      );
      const boysLove = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.example',
        name: 'Boys Love',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
      );

      expect(isAdultOnlyMihonSource(yaoi, source), isTrue);
      expect(isAdultOnlyMihonSource(boysLove, source), isTrue);
      expect(isYaoiMihonSource(yaoi, source), isTrue);
      expect(isYaoiMihonSource(boysLove, source), isTrue);
      expect(yaoi.isAdult, isTrue);
      expect(yaoi.isAdultOnly, isTrue);
    });

    test('separa las fuentes Yaoi de las de Hentai', () {
      const hentai = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.nhentai',
        name: 'NHentai',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
        nsfw: true,
      );
      const yaoi = MihonExtension(
        pkgName: 'eu.kanade.tachiyomi.extension.en.yaoi',
        name: 'Yaoi',
        versionName: '1.0',
        versionCode: 1,
        sources: [source],
        nsfw: true,
      );

      expect(isAdultMihonSource(hentai, source), isTrue);
      expect(isHentaiMihonSource(hentai, source), isTrue);
      expect(isYaoiMihonSource(hentai, source), isFalse);
      expect(isAdultMihonSource(yaoi, source), isTrue);
      expect(isHentaiMihonSource(yaoi, source), isFalse);
      expect(isYaoiMihonSource(yaoi, source), isTrue);
    });

    test('clasifica fuentes por idioma español e inglés', () {
      const spanish = MihonSourceInfo(
        id: 1,
        name: 'Español',
        language: 'es-la',
        supportsLatest: false,
      );
      const english = MihonSourceInfo(
        id: 2,
        name: 'English',
        language: 'en',
        supportsLatest: false,
      );
      const multilingual = MihonSourceInfo(
        id: 3,
        name: 'Multi',
        language: '',
        supportsLatest: false,
      );

      expect(isSpanishMihonSource(spanish), isTrue);
      expect(isEnglishMihonSource(spanish), isFalse);
      expect(isEnglishMihonSource(english), isTrue);
      expect(isSpanishMihonSource(english), isFalse);
      expect(isSpanishMihonSource(multilingual), isTrue);
      expect(isEnglishMihonSource(multilingual), isTrue);
    });
  });
}

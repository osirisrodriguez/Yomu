import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/core/utils/api_exception.dart';
import 'package:yomu/data/models/mihon_extension.dart';
import 'package:yomu/data/sources/mihon_host.dart';
import 'package:yomu/data/sources/mihon_source.dart';
import 'package:yomu/domain/models/manga_search_query.dart';

void main() {
  group('MihonSource', () {
    test('rechaza detalles con clasificación no permitida', () async {
      final source = MihonSource(
        _FakeMihonHost(
          details: const {
            'id': 'mihon.1.m.abc',
            'title': 'Adulto',
            'contentRating': 'pornographic',
          },
        ),
      );

      await expectLater(
        source.getDetails(
          'mihon.1.m.abc',
          contentRatings: const ['safe', 'suggestive'],
        ),
        throwsA(isA<ApiException>()),
      );

      final manga = await source.getDetails(
        'mihon.1.m.abc',
        contentRatings: const ['pornographic'],
      );
      expect(manga.contentRating, 'pornographic');
    });

    test(
      'filtra capítulos por idioma con respaldo si no hay coincidencias',
      () async {
        final source = MihonSource(
          _FakeMihonHost(
            chapters: const [
              {
                'id': 'en-1',
                'mangaId': 'manga',
                'title': 'English',
                'translatedLanguage': 'en',
              },
              {
                'id': 'es-1',
                'mangaId': 'manga',
                'title': 'Español',
                'translatedLanguage': 'es-la',
              },
            ],
          ),
        );

        final spanish = await source.getChapters(
          'manga',
          contentRatings: const ['safe'],
          language: 'es',
        );
        expect(spanish.map((chapter) => chapter.id), ['es-1']);

        final fallback = await source.getChapters(
          'manga',
          contentRatings: const ['safe'],
          language: 'fr',
        );
        expect(fallback.length, 2);

        final all = await source.getChapters(
          'manga',
          contentRatings: const ['safe'],
          language: '',
        );
        expect(all.length, 2);
      },
    );

    test(
      'descarta resultados de búsqueda con clasificación no permitida',
      () async {
        final source = MihonSource(
          _FakeMihonHost(
            searchResult: const MihonSearchPage(
              items: [
                {'id': 'safe', 'title': 'Seguro', 'contentRating': 'safe'},
                {
                  'id': 'adult',
                  'title': 'Adulto',
                  'contentRating': 'pornographic',
                },
              ],
              total: 2,
              hasMore: false,
            ),
          ),
        );

        final result = await source.search(
          const MangaSearchQuery(sourceId: 'mihon:1', contentRatings: ['safe']),
        );

        expect(result.items.map((manga) => manga.id), ['safe']);
      },
    );

    test('conserva las cabeceras de imagen devueltas por el host', () async {
      final source = MihonSource(
        _FakeMihonHost(
          pages: const [
            {
              'url': 'https://cdn.example/page-1.jpg',
              'headers': {'Referer': 'https://example.com'},
            },
            {'url': '', 'headers': <String, String>{}},
          ],
        ),
      );

      final pages = await source.getPages('mihon.1.c.abc', dataSaver: false);

      expect(pages, hasLength(1));
      expect(pages.single.index, 0);
      expect(pages.single.url, 'https://cdn.example/page-1.jpg');
      expect(pages.single.headers['Referer'], 'https://example.com');
    });

    test('separa hentai de general usando la etiqueta del manga', () async {
      final source = MihonSource(
        _FakeMihonHost(
          searchResult: const MihonSearchPage(
            items: [
              {
                'id': 'general',
                'title': 'General',
                'contentRating': 'safe',
                'tags': [
                  {'id': '1', 'name': 'Romance', 'group': 'genre'},
                ],
              },
              {
                'id': 'hentai',
                'title': 'Hentai',
                'contentRating': 'safe',
                'tags': [
                  {'id': '2', 'name': 'Hentai', 'group': 'genre'},
                ],
              },
            ],
            total: 2,
            hasMore: false,
          ),
        ),
      );

      final general = await source.search(
        const MangaSearchQuery(sourceId: 'mihon:1', contentRatings: ['safe']),
      );
      expect(general.items.map((manga) => manga.id), ['general']);

      final adult = await source.search(
        const MangaSearchQuery(
          sourceId: 'mihon:1',
          contentRatings: ['safe'],
          hentaiOnly: true,
        ),
      );
      expect(adult.items.map((manga) => manga.id), ['hentai']);
    });

    test('mueve yaoi a +18 aunque la fuente lo marque como safe', () async {
      final source = MihonSource(
        _FakeMihonHost(
          searchResult: const MihonSearchPage(
            items: [
              {
                'id': 'general',
                'title': 'General',
                'contentRating': 'safe',
                'tags': [
                  {'id': '1', 'name': 'Romance', 'group': 'genre'},
                ],
              },
              {
                'id': 'yaoi',
                'title': 'Historia',
                'contentRating': 'safe',
                'tags': [
                  {'id': '2', 'name': 'Yaoi', 'group': 'genre'},
                ],
              },
              {
                'id': 'yaoi-title',
                'title': 'Yaoi: Historia',
                'contentRating': 'safe',
              },
            ],
            total: 3,
            hasMore: false,
          ),
        ),
      );

      final general = await source.search(
        const MangaSearchQuery(sourceId: 'mihon:1', contentRatings: ['safe']),
      );
      expect(general.items.map((manga) => manga.id), ['general']);

      final adult = await source.search(
        const MangaSearchQuery(
          sourceId: 'mihon:1',
          contentRatings: ['safe'],
          hentaiOnly: true,
        ),
      );
      expect(adult.items.map((manga) => manga.id), ['yaoi', 'yaoi-title']);
    });

    test('reenvía los filtros de extensión al host', () async {
      final host = _FakeMihonHost(
        searchResult: const MihonSearchPage(
          items: [
            {'id': 'item', 'title': 'Item', 'contentRating': 'safe'},
          ],
          total: 1,
          hasMore: false,
        ),
      );
      final source = MihonSource(host);

      await source.search(
        const MangaSearchQuery(
          sourceId: 'mihon:1',
          contentRatings: ['safe'],
          extensionFilters: [
            {'path': '1', 'type': 'select', 'index': 2},
          ],
        ),
      );

      expect(host.lastFilters.single['path'], '1');
      expect(host.lastFilters.single['index'], 2);
    });

    test(
      'incluye en +18 mangas de fuentes hentai sin etiqueta Hentai',
      () async {
        final source = MihonSource(
          _FakeMihonHost(
            searchResult: const MihonSearchPage(
              items: [
                {
                  'id': 'hentai-source',
                  'title': 'Sin etiqueta Hentai',
                  'contentRating': 'pornographic',
                  'tags': [
                    {'id': '1', 'name': 'Big Breasts', 'group': 'genre'},
                  ],
                },
              ],
              total: 1,
              hasMore: false,
            ),
          ),
        );

        final adult = await source.search(
          const MangaSearchQuery(
            sourceId: 'mihon:1',
            contentRatings: ['pornographic'],
            hentaiOnly: true,
          ),
        );
        expect(adult.items.map((manga) => manga.id), ['hentai-source']);

        final general = await source.search(
          const MangaSearchQuery(
            sourceId: 'mihon:1',
            contentRatings: ['pornographic'],
          ),
        );
        expect(general.items, isEmpty);
      },
    );

    test('obtiene una vista previa desde el ID sin consultar al host', () {
      final payload = jsonEncode({
        'u': '/manga/1',
        't': 'Título de prueba',
        'a': 'Autor',
        'ar': 'Artista',
        'd': 'Descripción',
        'i': 'https://example.com/cover.jpg',
      });
      final encoded = base64Url
          .encode(utf8.encode(payload))
          .replaceAll('=', '');
      final source = MihonSource(_FakeMihonHost());

      final preview = source.preview('mihon.1.m.$encoded');
      expect(preview?.title, 'Título de prueba');
      expect(preview?.author, 'Autor');
      expect(preview?.artist, 'Artista');
      expect(preview?.coverUrl, 'https://example.com/cover.jpg');
      expect(source.preview('mihon.1.m.invalid'), isNull);
    });
  });
}

class _FakeMihonHost extends MihonHost {
  _FakeMihonHost({
    this.details = const {},
    this.chapters = const [],
    this.pages = const [],
    this.searchResult = const MihonSearchPage(
      items: [],
      total: 0,
      hasMore: false,
    ),
  });

  final Map<String, dynamic> details;
  final List<Map<String, dynamic>> chapters;
  final List<Map<String, dynamic>> pages;
  final MihonSearchPage searchResult;
  List<Map<String, dynamic>> lastFilters = const [];

  @override
  Future<Map<String, dynamic>> getDetails(String mangaId) async => details;

  @override
  Future<List<Map<String, dynamic>>> getChapters(String mangaId) async =>
      chapters;

  @override
  Future<List<Map<String, dynamic>>> getPages(String chapterId) async => pages;

  @override
  Future<MihonSearchPage> search({
    required String sourceId,
    required String query,
    required int page,
    required int pageSize,
    List<Map<String, dynamic>> filters = const [],
  }) async {
    lastFilters = filters;
    return searchResult;
  }
}

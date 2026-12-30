import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/data/models/chapter.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/models/manga_page.dart';
import 'package:yomu/domain/models/manga_search_query.dart';
import 'package:yomu/domain/sources/manga_source.dart';
import 'package:yomu/presentation/providers/app_providers.dart';
import 'package:yomu/presentation/screens/reader_screen.dart';
import 'package:yomu/presentation/widgets/vertical_page_list.dart';

const _manga = Manga(id: 'local:1:0', title: 'Obra', sourceId: 'local');

class _Source implements MangaSource {
  @override
  String get id => 'fake';

  @override
  Manga? preview(String mangaId) => null;

  @override
  Future<MangaPageResult> search(MangaSearchQuery query) =>
      throw UnimplementedError();

  @override
  Future<Manga> getDetails(
    String mangaId, {
    required List<String> contentRatings,
  }) async => _manga;

  @override
  Future<List<Chapter>> getChapters(
    String mangaId, {
    required List<String> contentRatings,
    required String language,
  }) async => [
    for (var i = 1; i <= 5; i++)
      Chapter(id: 'c$i', mangaId: mangaId, chapter: '$i'),
  ];

  @override
  Future<List<MangaPage>> getPages(String chapterId) async => [
    for (var i = 0; i < 10; i++)
      MangaPage(index: i, url: 'file:///no-existe/$chapterId/$i.jpg'),
  ];
}

void main() {
  testWidgets('leer hacia abajo avanza sin saltar de capítulo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        mangaSourceProvider.overrideWithValue(_Source()),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ReaderScreen(mangaId: 'local:1:0', chapterId: 'c3'),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Posición absoluta leída: capítulo * 10 + página.
    int position() {
      final last = container.read(libraryProvider).history.first;
      return int.parse(last.chapterId.substring(1)) * 10 + last.page;
    }

    expect(position(), 30);
    var previous = 30;
    for (var i = 0; i < 80; i++) {
      await tester.drag(
        find.byType(VerticalPageList),
        const Offset(0, -350),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      final current = position();
      expect(current - previous, inInclusiveRange(0, 1));
      previous = current;
    }
    expect(previous, greaterThan(45));

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  });
}

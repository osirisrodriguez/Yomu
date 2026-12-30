import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/data/models/chapter.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/models/reading_progress.dart';
import 'package:yomu/data/repositories/library_repository.dart';
import 'package:yomu/presentation/providers/app_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Historial oculto', () {
    late LibraryController controller;
    const manga = Manga(id: 'manga-1', title: 'Manga', sourceId: 'mihon');

    Chapter chapter(String number) =>
        Chapter(id: 'chapter-$number', mangaId: manga.id, chapter: number);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      controller = LibraryController(LibraryRepository(prefs));
    });

    test('un capítulo nuevo hereda el estado oculto del manga', () async {
      await controller.saveProgress(manga, chapter('4'));
      await controller.setMangaHistoryHidden(manga.id, true);

      await controller.saveProgress(manga, chapter('5'));

      expect(controller.state.hiddenHistory, contains('${manga.id}:chapter-5'));
      expect(
        controller.state.history.any(
          (item) => item.key == '${manga.id}:chapter-5',
        ),
        isTrue,
      );
    });

    test(
      'al mostrar el manga de nuevo el capítulo nuevo queda visible',
      () async {
        await controller.saveProgress(manga, chapter('4'));
        await controller.setMangaHistoryHidden(manga.id, true);
        await controller.setMangaHistoryHidden(manga.id, false);

        await controller.saveProgress(manga, chapter('5'));

        expect(
          controller.state.hiddenHistory,
          isNot(contains('${manga.id}:chapter-5')),
        );
      },
    );

    test('ocultar un capítulo antiguo no oculta los siguientes', () async {
      await controller.saveProgress(manga, chapter('4'));
      await controller.saveProgress(manga, chapter('5'));
      await controller.toggleHistoryHidden('${manga.id}:chapter-4');

      await controller.saveProgress(manga, chapter('6'));

      expect(
        controller.state.hiddenHistory,
        isNot(contains('${manga.id}:chapter-6')),
      );
    });

    test(
      'migra los mangas ocultos guardados por versiones anteriores',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repository = LibraryRepository(prefs);
        await repository.saveHistory([
          ReadingProgress(
            manga: manga,
            chapterId: 'chapter-4',
            chapterNumber: '4',
            chapterTitle: 'Capítulo 4',
            language: 'es',
            readAt: DateTime.now(),
            page: 0,
          ),
        ]);
        await repository.saveHiddenHistory({'${manga.id}:chapter-4'});

        final migrated = LibraryController(repository);
        expect(migrated.state.hiddenMangaIds, contains(manga.id));

        await migrated.saveProgress(manga, chapter('5'));

        expect(migrated.state.hiddenHistory, contains('${manga.id}:chapter-5'));
      },
    );
  });
}

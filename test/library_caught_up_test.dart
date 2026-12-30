import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/data/models/chapter.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/repositories/library_repository.dart';
import 'package:yomu/presentation/providers/app_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Mangas al día', () {
    late SharedPreferences prefs;
    late LibraryController controller;
    const manga = Manga(
      id: 'manga-1',
      title: 'Manga en curso',
      status: 'ongoing',
      sourceId: 'mihon',
    );

    Chapter chapter(String number) =>
        Chapter(id: 'chapter-$number', mangaId: manga.id, chapter: number);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      controller = LibraryController(LibraryRepository(prefs));
    });

    test(
      'lo oculta sin moverlo a vistos y lo conserva en el historial',
      () async {
        await controller.saveProgress(manga, chapter('4'));
        await controller.markMangaCaughtUp(manga.id);

        expect(controller.state.caughtUpMangaIds, contains(manga.id));
        expect(controller.state.viewed, isEmpty);
        expect(
          controller.state.history.any((item) => item.manga.id == manga.id),
          isTrue,
        );
        expect(
          controller.state.isCaughtUpHidden(manga.id, hasNewChapters: false),
          isTrue,
        );
        expect(
          controller.state.isCaughtUpHidden(manga.id, hasNewChapters: true),
          isFalse,
        );
      },
    );

    test('leer un capítulo distinto quita la ocultación automática', () async {
      await controller.saveProgress(manga, chapter('4'));
      await controller.markMangaCaughtUp(manga.id);

      await controller.saveProgress(manga, chapter('5'));

      expect(controller.state.caughtUpMangaIds, isNot(contains(manga.id)));
    });

    test('volver a leer el mismo capítulo mantiene la ocultación', () async {
      await controller.saveProgress(manga, chapter('4'));
      await controller.markMangaCaughtUp(manga.id);

      await controller.saveProgress(manga, chapter('4'), page: 2);

      expect(controller.state.caughtUpMangaIds, contains(manga.id));
    });

    test('mostrarlo de nuevo desde ocultos lo saca de al día', () async {
      await controller.saveProgress(manga, chapter('4'));
      await controller.markMangaCaughtUp(manga.id);

      await controller.setMangaHistoryHidden(manga.id, false);

      expect(controller.state.caughtUpMangaIds, isNot(contains(manga.id)));
    });

    test(
      'moverlo manualmente a vistos quita la ocultación automática',
      () async {
        await controller.saveProgress(manga, chapter('4'));
        await controller.markMangaCaughtUp(manga.id);
        final progress = controller.state.history.firstWhere(
          (item) => item.manga.id == manga.id,
        );

        await controller.markAsViewed(progress);

        expect(controller.state.caughtUpMangaIds, isNot(contains(manga.id)));
        expect(controller.state.viewed.single.manga.id, manga.id);
      },
    );

    test('persiste los mangas al día entre controladores', () async {
      await controller.saveProgress(manga, chapter('4'));
      await controller.markMangaCaughtUp(manga.id);

      final reloaded = LibraryController(LibraryRepository(prefs));

      expect(reloaded.state.caughtUpMangaIds, contains(manga.id));
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/data/models/chapter.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/repositories/library_repository.dart';
import 'package:yomu/presentation/providers/app_providers.dart';

String mihonId(String url, String cover) {
  final payload = base64Url.encode(
    utf8.encode(jsonEncode({'u': url, 't': 'Obra', 'i': cover})),
  );
  return 'mihon.1.m.${payload.replaceAll('=', '')}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final oldId = mihonId('/obra', 'vieja.jpg');
  final newId = mihonId('/obra', 'nueva.jpg');
  Manga manga(String id) => Manga(id: id, title: 'Obra', sourceId: 'mihon');
  Chapter chapter(String id) => Chapter(id: id, mangaId: 'x', chapter: '1');

  late LibraryRepository repository;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repository = LibraryRepository(await SharedPreferences.getInstance());
  });

  test('unifica al cargar una obra guardada con dos IDs', () async {
    final first = LibraryController(repository);
    await first.saveProgress(manga(oldId), chapter('c1'));
    await first.saveProgress(manga(newId), chapter('c2'));
    await first.toggleFavorite(manga(oldId));
    await first.setMangaAdultSection(oldId, true);
    await first.setMangaHistoryHidden(oldId, true);
    await first.flushProgress();

    final state = LibraryController(repository).state;
    expect(state.history.map((item) => item.manga.id).toSet(), {newId});
    expect(state.favorites.single.id, newId);
    expect(state.readFor(newId), {'c1', 'c2'});
    expect(state.adultSections, {newId: true});
    expect(state.hiddenMangaIds, {newId});
    expect(state.hiddenHistory, {'$newId:c1'});
    expect(state.knownIdFor(manga(oldId).identityKey), newId);
  });

  test('no mezcla obras distintas', () {
    final other = mihonId('/otra', 'vieja.jpg');
    expect(LibraryRepository.idAliases([oldId, other, 'local:1:0']), isEmpty);
  });

  test('el progreso se escribe al descartar el controlador', () async {
    final controller = LibraryController(repository);
    await controller.saveProgress(manga(newId), chapter('c1'), page: 7);
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(repository.loadHistory().single.page, 7);
  });
}

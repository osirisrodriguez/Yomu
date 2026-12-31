import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/local_manga.dart';
import '../../data/repositories/local_library_store.dart';
import '../../data/sources/local_import_host.dart';
import '../../data/sources/local_manga_source.dart';

final localImportHostProvider = Provider<LocalImportHost>((ref) {
  return LocalImportHost();
});

final localLibraryStoreProvider = Provider<LocalLibraryStore>((ref) {
  return LocalLibraryStore(ref.watch(localImportHostProvider));
});

final localMangaSourceProvider = Provider<LocalMangaSource>((ref) {
  return LocalMangaSource(ref.watch(localLibraryStoreProvider));
});

final localLibraryProvider =
    StateNotifierProvider<
      LocalLibraryController,
      AsyncValue<List<LocalMangaRecord>>
    >((ref) {
      return LocalLibraryController(ref.watch(localLibraryStoreProvider))
        ..load();
    });

class LocalLibraryController
    extends StateNotifier<AsyncValue<List<LocalMangaRecord>>> {
  LocalLibraryController(this._store) : super(const AsyncValue.loading());

  final LocalLibraryStore _store;

  Future<void> load() async {
    try {
      state = AsyncValue.data(await _store.records());
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  Future<LocalImportSummary> importFolder() => _import(_store.importFolder);

  Future<LocalImportSummary> importFiles() => _import(_store.importFiles);

  Future<LocalImportSummary> _import(
    Future<LocalImportSummary> Function() run,
  ) async {
    final summary = await run();
    if (!summary.cancelled) {
      state = AsyncValue.data(await _store.records());
    }
    return summary;
  }

  Future<void> remove(LocalMangaRecord record) async {
    await _store.delete(record);
    state = AsyncValue.data(await _store.records());
  }
}

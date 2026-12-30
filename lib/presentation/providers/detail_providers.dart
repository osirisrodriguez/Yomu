import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/metadata.dart';
import '../../domain/models/chapter_query.dart';
import 'app_providers.dart';

final mangaProvider = FutureProvider.autoDispose.family<Manga, String>((
  ref,
  mangaId,
) {
  final settings = ref.watch(settingsProvider);
  return ref
      .watch(mangaRepositoryProvider)
      .getDetails(mangaId, contentRatings: settings.effectiveContentRatings);
});

final chaptersProvider = FutureProvider.autoDispose
    .family<List<Chapter>, ChapterQuery>((ref, query) {
      final settings = ref.watch(settingsProvider);
      return ref
          .watch(mangaRepositoryProvider)
          .getChapters(
            query.mangaId,
            contentRatings: settings.effectiveContentRatings,
            language: query.language,
          );
    });

final mangaMetadataProvider = FutureProvider.autoDispose
    .family<MangaMetadata, String>((ref, mangaId) async {
      if (mangaId.startsWith('local:')) return const MangaMetadata();
      final settings = ref.watch(settingsProvider);
      final repository = ref.read(mangaRepositoryProvider);
      // Las fuentes Mihon permiten decodificar el t��tulo del ID. As�� las
      // APIs externas arrancan a la vez que los detalles de la extensi��n.
      final preview = repository.preview(mangaId);
      if (preview != null) {
        return repository.getMetadata(preview, settings);
      }
      final manga = await ref.watch(mangaProvider(mangaId).future);
      return repository.getMetadata(manga, settings);
    });

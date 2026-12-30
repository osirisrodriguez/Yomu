import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/manga_page.dart';
import 'app_providers.dart';

/// Páginas del capítulo. No se cachean porque las URLs de MangaDex expiran.
final chapterPagesProvider = FutureProvider.autoDispose
    .family<List<MangaPage>, String>((ref, chapterId) {
      final settings = ref.watch(settingsProvider);
      return ref
          .watch(mangaRepositoryProvider)
          .getPages(chapterId, dataSaver: settings.dataSaver);
    });

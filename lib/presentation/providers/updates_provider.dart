import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/chapter_order.dart';
import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/reading_progress.dart';
import 'app_providers.dart';
import 'offline_provider.dart';

/// Capítulos nuevos detectados para un manga de la biblioteca.
class MangaUpdateInfo {
  const MangaUpdateInfo({
    required this.mangaId,
    required this.newChapters,
    this.latestChapterTitle,
    this.latestChapterNumber,
  });

  final String mangaId;
  final int newChapters;
  final String? latestChapterTitle;
  final String? latestChapterNumber;

  bool get hasNewChapters => newChapters > 0;
}

/// Revisa las extensiones y devuelve los mangas con capítulos posteriores al
/// último leído. Se consulta en segundo plano al abrir Inicio o Biblioteca.
final mangaUpdatesProvider = FutureProvider<Map<String, MangaUpdateInfo>>((
  ref,
) async {
  if (ref.watch(offlineModeProvider)) return const {};
  // Solo se recalcula cuando cambia algo que afecta a los capítulos nuevos
  // (mangas de la biblioteca, último capítulo leído o capítulos marcados como
  // leídos). Antes se recalculaba en cada cambio de progreso, es decir, en
  // cada página leída, lanzando un escaneo completo de la biblioteca.
  ref.watch(libraryProvider.select(_updatesSignature));
  final library = ref.read(libraryProvider);
  final settings = ref.watch(settingsProvider);
  final repository = ref.watch(mangaRepositoryProvider);

  final candidates = <String, Manga>{};

  void addManga(Manga? manga) {
    if (manga == null || !manga.isMihon) return;
    if (!settings.allowsContentRating(manga.contentRating)) return;
    if (!settings.adultSectionUnlocked && manga.isAdultContent) return;
    candidates[manga.id] = manga;
  }

  for (final manga in library.favorites) {
    addManga(manga);
  }
  for (final progress in library.history) {
    addManga(progress.manga);
  }
  for (final progress in library.viewed) {
    addManga(progress.manga);
  }

  if (candidates.isEmpty) return const {};

  final entries = candidates.values.toList(growable: false);
  final result = <String, MangaUpdateInfo>{};
  const concurrency = 4;

  for (var index = 0; index < entries.length; index += concurrency) {
    final batch = entries.skip(index).take(concurrency);
    final updates = await Future.wait(
      batch.map((manga) async {
        try {
          final chapters = await repository.getChapters(
            manga.id,
            contentRatings: settings.effectiveContentRatings,
            language: settings.chapterLanguage,
          );
          return _updateFor(manga, chapters, library);
        } catch (_) {
          return null;
        }
      }),
    );
    for (final update in updates) {
      if (update != null && update.hasNewChapters) {
        result[update.mangaId] = update;
      }
    }
  }

  return result;
});

int _updatesSignature(LibraryState library) {
  final ids = <String>{};
  final lastProgress = <String, String>{};

  for (final manga in library.favorites) {
    if (manga.isMihon) ids.add(manga.id);
  }
  for (final progress in [...library.history, ...library.viewed]) {
    if (!progress.manga.isMihon) continue;
    ids.add(progress.manga.id);
    lastProgress.putIfAbsent(progress.manga.id, () => progress.key);
  }

  final ordered = ids.toList()..sort();
  var hash = ordered.length;
  for (final id in ordered) {
    hash = Object.hash(
      hash,
      id,
      lastProgress[id],
      library.readChapters[id]?.length ?? 0,
    );
  }
  return hash;
}

MangaUpdateInfo? _updateFor(
  Manga manga,
  List<Chapter> chapters,
  LibraryState library,
) {
  if (chapters.isEmpty) return null;

  ReadingProgress? progress;
  for (final item in [...library.history, ...library.viewed]) {
    if (item.manga.id == manga.id) {
      progress = item;
      break;
    }
  }
  // Sin una lectura previa no podemos hablar de capítulos "nuevos".
  if (progress == null) return null;

  final readIds = library.readFor(manga.id);
  final readChapters = chapters
      .where((chapter) => readIds.contains(chapter.id))
      .toList(growable: false);

  double? lastReadNumber;
  DateTime? lastReadAt;
  for (final chapter in readChapters) {
    final number = chapterNumberValue(chapter);
    if (number != null && (lastReadNumber == null || number > lastReadNumber)) {
      lastReadNumber = number;
    }
    final date = chapter.publishAt;
    if (date != null && (lastReadAt == null || date.isAfter(lastReadAt))) {
      lastReadAt = date;
    }
  }

  lastReadNumber ??= _numberFromProgress(progress);
  lastReadAt ??= progress.readAt;

  final unread = chapters
      .where((chapter) => !readIds.contains(chapter.id))
      .toList(growable: false);
  if (unread.isEmpty) return null;

  final newChapters = unread
      .where((chapter) {
        final number = chapterNumberValue(chapter);
        if (lastReadNumber != null && number != null) {
          return number > lastReadNumber + 0.0001;
        }
        final date = chapter.publishAt;
        return date != null && date.isAfter(lastReadAt!);
      })
      .toList(growable: false);

  if (newChapters.isEmpty) return null;

  newChapters.sort(compareChapters);
  final latest = newChapters.last;
  return MangaUpdateInfo(
    mangaId: manga.id,
    newChapters: newChapters.length,
    latestChapterTitle: latest.displayTitle,
    latestChapterNumber: latest.chapter,
  );
}

double? _numberFromProgress(ReadingProgress progress) {
  final raw = progress.chapterNumber.trim().replaceAll(',', '.');
  final direct = double.tryParse(raw);
  if (direct != null) return direct;
  final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(progress.chapterTitle);
  if (match == null) return null;
  return double.tryParse(match.group(1)!.replaceAll(',', '.'));
}

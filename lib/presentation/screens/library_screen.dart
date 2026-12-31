import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/chapter_order.dart';
import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/reading_progress.dart';
import '../../domain/models/chapter_query.dart';
import '../providers/app_providers.dart';
import '../providers/detail_providers.dart';
import '../providers/offline_provider.dart';
import '../providers/updates_provider.dart';
import '../widgets/cover_image.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/new_chapter_badge.dart';
import '../widgets/state_views.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final library = ref.watch(libraryProvider);
    final updates = ref.watch(mangaUpdatesProvider).valueOrNull ?? const {};
    final hiddenOnly = ref.watch(libraryHiddenOnlyProvider);
    final offline = ref.watch(offlineModeProvider);
    final allowed = settings.effectiveContentRatings.toSet();
    final adultSections = library.adultSections;

    bool inAdult(Manga manga) =>
        adultSections[manga.id] ?? manga.isAdultContent;

    bool visible(ReadingProgress progress) {
      if (inAdult(progress.manga) && !settings.adultSectionUnlocked) {
        return false;
      }
      return (progress.manga.isLocal || (progress.manga.isMihon && !offline)) &&
          allowed.contains(progress.manga.contentRating);
    }

    final hiddenKeys = library.hiddenHistory;
    final hiddenMangaIds = library.hiddenMangaIds;
    bool isManuallyHidden(ReadingProgress progress) =>
        hiddenKeys.contains(progress.key) ||
        hiddenMangaIds.contains(progress.manga.id);
    bool isCaughtUp(ReadingProgress progress) => library.isCaughtUpHidden(
      progress.manga.id,
      hasNewChapters: updates[progress.manga.id]?.hasNewChapters ?? false,
    );

    final allHistory = library.history.where(visible).toList(growable: false);
    final hiddenHistory = allHistory
        .where(isManuallyHidden)
        .toList(growable: false);
    final caughtUpHistory = allHistory
        .where(
          (progress) => !isManuallyHidden(progress) && isCaughtUp(progress),
        )
        .toList(growable: false);
    final generalHistory = allHistory
        .where(
          (progress) => !isManuallyHidden(progress) && !isCaughtUp(progress),
        )
        .toList(growable: false);

    final allViewed = library.viewed.where(visible).toList(growable: false);
    final hiddenViewed = allViewed
        .where(isManuallyHidden)
        .toList(growable: false);
    final generalViewed = allViewed
        .where((progress) => !isManuallyHidden(progress))
        .toList(growable: false);

    final historySource = hiddenOnly ? hiddenHistory : generalHistory;
    final viewedSource = hiddenOnly ? hiddenViewed : generalViewed;
    final continueSource = _continueReading(historySource);
    final caughtUpSource = hiddenOnly
        ? const <ReadingProgress>[]
        : _continueReading(caughtUpHistory);

    final continueGeneral = continueSource
        .where((progress) => !inAdult(progress.manga))
        .toList(growable: false);
    final continueAdult = continueSource
        .where((progress) => inAdult(progress.manga))
        .toList(growable: false);

    final caughtUpGeneral = caughtUpSource
        .where((progress) => !inAdult(progress.manga))
        .toList(growable: false);
    final caughtUpAdult = caughtUpSource
        .where((progress) => inAdult(progress.manga))
        .toList(growable: false);

    final historyGeneral = historySource
        .where((progress) => !inAdult(progress.manga))
        .toList(growable: false);
    final historyAdult = historySource
        .where((progress) => inAdult(progress.manga))
        .toList(growable: false);

    final viewedGeneral = viewedSource
        .where((progress) => !inAdult(progress.manga))
        .toList(growable: false);
    final viewedAdult = viewedSource
        .where((progress) => inAdult(progress.manga))
        .toList(growable: false);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: GlassAppBar(
          title: const Text('Biblioteca'),
          actions: [
            GlassIconButton(
              tooltip: 'Mangas importados',
              onPressed: () => context.push('/local'),
              icon: Icons.folder_open_outlined,
            ),
            const SizedBox(width: 4),
            if (updates.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: Tooltip(
                    message: '${updates.length} manga(s) con capítulos nuevos',
                    child: NewChapterBadge(count: updates.length),
                  ),
                ),
              ),
            // Sin internet la lista está filtrada: vaciarla borraría también
            // lo que no se ve.
            if (allHistory.isNotEmpty && !offline)
              GlassIconButton(
                tooltip: 'Borrar historial',
                onPressed: () => _confirmClearHistory(context, ref),
                icon: Icons.delete_sweep_outlined,
              ),
            const SizedBox(width: 10),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Continuar (${continueSource.length})'),
              Tab(text: 'Historial (${historySource.length})'),
              Tab(text: 'Vistos (${viewedSource.length})'),
              Tab(text: 'Al día (${caughtUpSource.length})'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (hiddenOnly)
              _HiddenModeBanner(
                onExit: () {
                  ref.read(libraryHiddenOnlyProvider.notifier).state = false;
                },
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _ContinueTab(
                    items: continueGeneral,
                    adultItems: continueAdult,
                    updates: updates,
                    hiddenOnly: hiddenOnly,
                    onMoveSection: (progress) =>
                        _moveSection(context, ref, progress.manga),
                    onToggleItemHidden: (progress) {
                      ref
                          .read(libraryProvider.notifier)
                          .setMangaHistoryHidden(
                            progress.manga.id,
                            !hiddenOnly,
                          );
                    },
                    onMarkViewed: (progress) =>
                        _moveToViewed(context, ref, progress),
                    onShowChapters: (progress) =>
                        _showChapters(context, progress),
                  ),
                  _HistoryTab(
                    items: historyGeneral,
                    adultItems: historyAdult,
                    updates: updates,
                    hiddenOnly: hiddenOnly,
                    onMoveSection: (progress) =>
                        _moveSection(context, ref, progress.manga),
                    onToggleItemHidden: (progress) {
                      ref
                          .read(libraryProvider.notifier)
                          .setMangaHistoryHidden(
                            progress.manga.id,
                            !hiddenOnly,
                          );
                    },
                    onMarkViewed: (progress) =>
                        _moveToViewed(context, ref, progress),
                    onShowChapters: (progress) =>
                        _showChapters(context, progress),
                  ),
                  _ViewedTab(
                    items: viewedGeneral,
                    adultItems: viewedAdult,
                    updates: updates,
                    hiddenOnly: hiddenOnly,
                    onMoveSection: (progress) =>
                        _moveSection(context, ref, progress.manga),
                    onToggleItemHidden: (progress) {
                      ref
                          .read(libraryProvider.notifier)
                          .setMangaHistoryHidden(
                            progress.manga.id,
                            !hiddenOnly,
                          );
                    },
                    onRestore: (progress) {
                      ref
                          .read(libraryProvider.notifier)
                          .restoreViewed(progress.manga.id);
                      _showRestoredSnackBar(context, progress);
                    },
                    onShowChapters: (progress) =>
                        _showChapters(context, progress),
                    onClear: offline
                        ? null
                        : () => _confirmClearViewed(context, ref),
                  ),
                  _CaughtUpTab(
                    items: caughtUpGeneral,
                    adultItems: caughtUpAdult,
                    hiddenOnly: hiddenOnly,
                    onMoveSection: (progress) =>
                        _moveSection(context, ref, progress.manga),
                    onShowChapters: (progress) =>
                        _showChapters(context, progress),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<ReadingProgress> _continueReading(List<ReadingProgress> history) {
    final seen = <String>{};
    final result = <ReadingProgress>[];
    for (final progress in history) {
      if (seen.add(progress.manga.id)) result.add(progress);
    }
    return result;
  }

  Future<void> _moveToViewed(
    BuildContext context,
    WidgetRef ref,
    ReadingProgress progress,
  ) async {
    await ref.read(libraryProvider.notifier).markAsViewed(progress);
    if (!context.mounted) return;
    _showViewedSnackBar(context, ref, progress);
  }

  void _showViewedSnackBar(
    BuildContext context,
    WidgetRef ref,
    ReadingProgress progress,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${progress.manga.title} movido a Vistos'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () {
            ref.read(libraryProvider.notifier).restoreViewed(progress.manga.id);
          },
        ),
      ),
    );
  }

  void _showRestoredSnackBar(BuildContext context, ReadingProgress progress) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text('${progress.manga.title} devuelto al historial')),
    );
  }

  void _showChapters(BuildContext context, ReadingProgress progress) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChapterListSheet(progress: progress),
    );
  }

  Future<void> _moveSection(
    BuildContext context,
    WidgetRef ref,
    Manga manga,
  ) async {
    final current = ref.read(libraryProvider).adultSectionFor(manga.id);
    final automaticAdult = manga.isAdultContent;
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        Widget option({
          required String value,
          required IconData icon,
          required String title,
          required String subtitle,
          required bool selected,
        }) {
          return ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: selected ? const Icon(Icons.check) : null,
            onTap: () => Navigator.of(sheetContext).pop(value),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'Mover "${manga.title}"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              option(
                value: 'auto',
                icon: Icons.auto_awesome_outlined,
                title: 'Automático',
                subtitle: automaticAdult
                    ? 'Se muestra en la sección +18'
                    : 'Se muestra en la sección General',
                selected: current == null,
              ),
              option(
                value: 'adult',
                icon: Icons.explicit_outlined,
                title: '+18',
                subtitle: 'Solo visible con la sección +18 desbloqueada',
                selected: current == true,
              ),
              option(
                value: 'general',
                icon: Icons.public,
                title: 'General',
                subtitle: 'Se muestra en la sección general',
                selected: current == false,
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (selected == null || !context.mounted) return;
    bool? adult;
    if (selected == 'adult') adult = true;
    if (selected == 'general') adult = false;
    await ref
        .read(libraryProvider.notifier)
        .setMangaAdultSection(manga.id, adult);
  }

  Future<void> _confirmClearHistory(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Borrar historial'),
        content: const Text(
          'Se eliminarán todos los progresos y las marcas de lectura '
          'guardados. Tus favoritos y la lista de vistos se conservarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryProvider.notifier).clearHistory();
    }
  }

  Future<void> _confirmClearViewed(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Vaciar vistos'),
        content: const Text(
          'Se eliminará la lista de mangas vistos. El historial y los '
          'favoritos no se tocan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryProvider.notifier).clearViewed();
    }
  }
}

class _HiddenModeBanner extends StatelessWidget {
  const _HiddenModeBanner({required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: GlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        blurSigma: 0,
        child: InkWell(
          onTap: onExit,
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.visibility_off_outlined, size: 18, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mostrando mangas ocultos · doble toque en Biblioteca '
                    'para volver a los generales',
                    maxLines: 2,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.close, size: 16, color: Colors.white54),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueTab extends StatelessWidget {
  const _ContinueTab({
    required this.items,
    required this.adultItems,
    required this.updates,
    required this.hiddenOnly,
    required this.onMoveSection,
    required this.onToggleItemHidden,
    required this.onMarkViewed,
    required this.onShowChapters,
  });

  final List<ReadingProgress> items;
  final List<ReadingProgress> adultItems;
  final Map<String, MangaUpdateInfo> updates;
  final bool hiddenOnly;
  final ValueChanged<ReadingProgress> onMoveSection;
  final ValueChanged<ReadingProgress> onToggleItemHidden;
  final ValueChanged<ReadingProgress> onMarkViewed;
  final ValueChanged<ReadingProgress> onShowChapters;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && adultItems.isEmpty) {
      return AppEmptyView(
        icon: hiddenOnly
            ? Icons.visibility_off_outlined
            : Icons.play_circle_outline,
        title: hiddenOnly ? 'Sin mangas ocultos' : 'Nada que continuar',
        message: hiddenOnly
            ? 'Doble toque en el icono Biblioteca para volver a los mangas '
                  'generales.'
            : 'Los capítulos que leas aparecerán aquí.',
      );
    }

    final rows = <Widget>[];
    void addSection({
      required String label,
      required IconData icon,
      required Color color,
      required List<ReadingProgress> entries,
    }) {
      if (entries.isEmpty) return;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        _LibrarySectionHeader(
          label: label,
          count: entries.length,
          icon: icon,
          color: color,
        ),
      );
      rows.add(const SizedBox(height: 10));
      for (final progress in entries) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildTile(context, progress),
          ),
        );
      }
    }

    addSection(
      label: hiddenOnly ? 'Ocultos' : 'General',
      icon: hiddenOnly ? Icons.visibility_off_outlined : Icons.public,
      color: hiddenOnly
          ? Theme.of(context).colorScheme.primary
          : Colors.white70,
      entries: items,
    );
    addSection(
      label: '+18',
      icon: Icons.explicit_outlined,
      color: Colors.redAccent,
      entries: adultItems,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 128),
      children: rows,
    );
  }

  Widget _buildTile(BuildContext context, ReadingProgress progress) {
    return Dismissible(
      key: ValueKey('continue-${progress.key}'),
      direction: DismissDirection.endToStart,
      background: const _ViewedSwipeBackground(),
      onDismissed: (_) => onMarkViewed(progress),
      child: _ProgressTile(
        progress: progress,
        newChapters: updates[progress.manga.id]?.newChapters ?? 0,
        hidden: hiddenOnly,
        onTap: () => _open(context, progress),
        onLongPress: () => onMoveSection(progress),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Mover a +18 o General',
              visualDensity: VisualDensity.compact,
              onPressed: () => onMoveSection(progress),
              icon: const Icon(Icons.swap_horiz, size: 20),
            ),
            IconButton(
              tooltip: 'Ver capítulos',
              visualDensity: VisualDensity.compact,
              onPressed: () => onShowChapters(progress),
              icon: const Icon(Icons.format_list_bulleted),
            ),
            IconButton(
              tooltip: hiddenOnly ? 'Mostrar de nuevo' : 'Ocultar de continuar',
              visualDensity: VisualDensity.compact,
              onPressed: () => onToggleItemHidden(progress),
              icon: Icon(
                hiddenOnly
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: hiddenOnly ? Colors.white38 : Colors.white70,
              ),
            ),
            FilledButton.tonal(
              onPressed: () => _open(context, progress),
              child: const Text('Leer'),
            ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, ReadingProgress progress) {
    context.push(
      '/manga/${Uri.encodeComponent(progress.manga.id)}/read/'
      '${Uri.encodeComponent(progress.chapterId)}'
      '?lang=${Uri.encodeComponent(progress.language)}',
    );
  }
}

class _CaughtUpTab extends StatelessWidget {
  const _CaughtUpTab({
    required this.items,
    required this.adultItems,
    required this.hiddenOnly,
    required this.onMoveSection,
    required this.onShowChapters,
  });

  final List<ReadingProgress> items;
  final List<ReadingProgress> adultItems;
  final bool hiddenOnly;
  final ValueChanged<ReadingProgress> onMoveSection;
  final ValueChanged<ReadingProgress> onShowChapters;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && adultItems.isEmpty) {
      return AppEmptyView(
        icon: Icons.check_circle_outline,
        title: 'Sin mangas al día',
        message: hiddenOnly
            ? 'Doble toque en el icono Biblioteca para volver a los mangas '
                  'generales.'
            : 'Los mangas en curso que termines de leer aparecerán aquí y '
                  'volverán a Continuar cuando tengan un capítulo nuevo.',
      );
    }

    final rows = <Widget>[];
    void addSection({
      required String label,
      required IconData icon,
      required Color color,
      required List<ReadingProgress> entries,
    }) {
      if (entries.isEmpty) return;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        _LibrarySectionHeader(
          label: label,
          count: entries.length,
          icon: icon,
          color: color,
        ),
      );
      rows.add(const SizedBox(height: 10));
      for (final progress in entries) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildTile(context, progress),
          ),
        );
      }
    }

    addSection(
      label: 'General',
      icon: Icons.public,
      color: Colors.white70,
      entries: items,
    );
    addSection(
      label: '+18',
      icon: Icons.explicit_outlined,
      color: Colors.redAccent,
      entries: adultItems,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 128),
      children: rows,
    );
  }

  Widget _buildTile(BuildContext context, ReadingProgress progress) {
    return _ProgressTile(
      progress: progress,
      hidden: hiddenOnly,
      onTap: () => _open(context, progress),
      onLongPress: () => onMoveSection(progress),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Mover a +18 o General',
            visualDensity: VisualDensity.compact,
            onPressed: () => onMoveSection(progress),
            icon: const Icon(Icons.swap_horiz, size: 20),
          ),
          IconButton(
            tooltip: 'Ver capítulos',
            visualDensity: VisualDensity.compact,
            onPressed: () => onShowChapters(progress),
            icon: const Icon(Icons.format_list_bulleted),
          ),
          FilledButton.tonal(
            onPressed: () => _open(context, progress),
            child: const Text('Leer'),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, ReadingProgress progress) {
    context.push(
      '/manga/${Uri.encodeComponent(progress.manga.id)}/read/'
      '${Uri.encodeComponent(progress.chapterId)}'
      '?lang=${Uri.encodeComponent(progress.language)}',
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({
    required this.items,
    required this.adultItems,
    required this.updates,
    required this.hiddenOnly,
    required this.onMoveSection,
    required this.onToggleItemHidden,
    required this.onMarkViewed,
    required this.onShowChapters,
  });

  final List<ReadingProgress> items;
  final List<ReadingProgress> adultItems;
  final Map<String, MangaUpdateInfo> updates;
  final bool hiddenOnly;
  final ValueChanged<ReadingProgress> onMoveSection;
  final ValueChanged<ReadingProgress> onToggleItemHidden;
  final ValueChanged<ReadingProgress> onMarkViewed;
  final ValueChanged<ReadingProgress> onShowChapters;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && adultItems.isEmpty) {
      return AppEmptyView(
        icon: hiddenOnly ? Icons.visibility_off_outlined : Icons.history,
        title: hiddenOnly ? 'Sin historial oculto' : 'Historial vacío',
        message: hiddenOnly
            ? 'Doble toque en el icono Biblioteca para volver a los mangas '
                  'generales.'
            : 'Tu actividad de lectura se guardará aquí.',
      );
    }

    final rows = <Widget>[];
    void addSection({
      required String label,
      required IconData icon,
      required Color color,
      required List<ReadingProgress> entries,
    }) {
      if (entries.isEmpty) return;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        _LibrarySectionHeader(
          label: label,
          count: entries.length,
          icon: icon,
          color: color,
        ),
      );
      rows.add(const SizedBox(height: 10));
      for (final progress in entries) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildTile(context, progress),
          ),
        );
      }
    }

    addSection(
      label: hiddenOnly ? 'Ocultos' : 'General',
      icon: hiddenOnly ? Icons.visibility_off_outlined : Icons.public,
      color: hiddenOnly
          ? Theme.of(context).colorScheme.primary
          : Colors.white70,
      entries: items,
    );
    addSection(
      label: '+18',
      icon: Icons.explicit_outlined,
      color: Colors.redAccent,
      entries: adultItems,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 128),
      children: rows,
    );
  }

  Widget _buildTile(BuildContext context, ReadingProgress progress) {
    return Dismissible(
      key: ValueKey('history-${progress.key}'),
      direction: DismissDirection.endToStart,
      background: const _ViewedSwipeBackground(),
      onDismissed: (_) => onMarkViewed(progress),
      child: _ProgressTile(
        progress: progress,
        newChapters: updates[progress.manga.id]?.newChapters ?? 0,
        hidden: hiddenOnly,
        onTap: () => _open(context, progress),
        onLongPress: () => onMoveSection(progress),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Mover a +18 o General',
              visualDensity: VisualDensity.compact,
              onPressed: () => onMoveSection(progress),
              icon: const Icon(Icons.swap_horiz, size: 20),
            ),
            IconButton(
              tooltip: 'Ver capítulos',
              visualDensity: VisualDensity.compact,
              onPressed: () => onShowChapters(progress),
              icon: const Icon(Icons.format_list_bulleted),
            ),
            IconButton(
              tooltip: hiddenOnly
                  ? 'Mostrar en el historial'
                  : 'Ocultar del historial',
              visualDensity: VisualDensity.compact,
              onPressed: () => onToggleItemHidden(progress),
              icon: Icon(
                hiddenOnly
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: hiddenOnly ? Colors.white38 : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, ReadingProgress progress) {
    context.push(
      '/manga/${Uri.encodeComponent(progress.manga.id)}/read/'
      '${Uri.encodeComponent(progress.chapterId)}'
      '?lang=${Uri.encodeComponent(progress.language)}',
    );
  }
}

class _ViewedTab extends StatelessWidget {
  const _ViewedTab({
    required this.items,
    required this.adultItems,
    required this.updates,
    required this.hiddenOnly,
    required this.onMoveSection,
    required this.onToggleItemHidden,
    required this.onRestore,
    required this.onShowChapters,
    required this.onClear,
  });

  final List<ReadingProgress> items;
  final List<ReadingProgress> adultItems;
  final Map<String, MangaUpdateInfo> updates;
  final bool hiddenOnly;
  final ValueChanged<ReadingProgress> onMoveSection;
  final ValueChanged<ReadingProgress> onToggleItemHidden;
  final ValueChanged<ReadingProgress> onRestore;
  final ValueChanged<ReadingProgress> onShowChapters;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && adultItems.isEmpty) {
      return AppEmptyView(
        icon: hiddenOnly
            ? Icons.visibility_off_outlined
            : Icons.check_circle_outline,
        title: hiddenOnly ? 'Sin vistos ocultos' : 'Sin mangas vistos',
        message: hiddenOnly
            ? 'Doble toque en el icono Biblioteca para volver a los mangas '
                  'generales.'
            : 'Desliza una lectura de Continuar o Historial hacia la '
                  'izquierda para moverla aquí.',
      );
    }

    final rows = <Widget>[];
    void addSection({
      required String label,
      required IconData icon,
      required Color color,
      required List<ReadingProgress> entries,
    }) {
      if (entries.isEmpty) return;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        _LibrarySectionHeader(
          label: label,
          count: entries.length,
          icon: icon,
          color: color,
        ),
      );
      rows.add(const SizedBox(height: 10));
      for (final progress in entries) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildTile(context, progress),
          ),
        );
      }
    }

    addSection(
      label: hiddenOnly ? 'Ocultos' : 'General',
      icon: hiddenOnly ? Icons.visibility_off_outlined : Icons.public,
      color: hiddenOnly
          ? Theme.of(context).colorScheme.primary
          : Colors.white70,
      entries: items,
    );
    addSection(
      label: '+18',
      icon: Icons.explicit_outlined,
      color: Colors.redAccent,
      entries: adultItems,
    );
    if (!hiddenOnly) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: const Text('Vaciar vistos'),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 128),
      children: rows,
    );
  }

  Widget _buildTile(BuildContext context, ReadingProgress progress) {
    return Dismissible(
      key: ValueKey('viewed-${progress.key}'),
      direction: DismissDirection.startToEnd,
      background: const _RestoreSwipeBackground(),
      onDismissed: (_) => onRestore(progress),
      child: _ProgressTile(
        progress: progress,
        newChapters: updates[progress.manga.id]?.newChapters ?? 0,
        viewed: true,
        hidden: hiddenOnly,
        onTap: () => onShowChapters(progress),
        onLongPress: () => onMoveSection(progress),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Mover a +18 o General',
              visualDensity: VisualDensity.compact,
              onPressed: () => onMoveSection(progress),
              icon: const Icon(Icons.swap_horiz, size: 20),
            ),
            IconButton(
              tooltip: 'Ver capítulos',
              visualDensity: VisualDensity.compact,
              onPressed: () => onShowChapters(progress),
              icon: const Icon(Icons.format_list_bulleted),
            ),
            IconButton(
              tooltip: hiddenOnly ? 'Mostrar de nuevo' : 'Ocultar de vistos',
              visualDensity: VisualDensity.compact,
              onPressed: () => onToggleItemHidden(progress),
              icon: Icon(
                hiddenOnly
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: hiddenOnly ? Colors.white38 : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibrarySectionHeader extends StatelessWidget {
  const _LibrarySectionHeader({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          '$label ($count)',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(fontWeight: FontWeight.w700, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.10),
          ),
        ),
      ],
    );
  }
}

class _ProgressTile extends StatelessWidget {
  const _ProgressTile({
    required this.progress,
    required this.onTap,
    this.onLongPress,
    this.trailing,
    this.hidden = false,
    this.viewed = false,
    this.newChapters = 0,
  });

  final ReadingProgress progress;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool hidden;
  final bool viewed;
  final int newChapters;

  @override
  Widget build(BuildContext context) {
    final time = _timeAgo(progress.lastActivityAt);
    return Opacity(
      opacity: hidden ? 0.5 : 1,
      child: GlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(22)),
        blurSigma: 0,
        child: ListTile(
          onTap: onTap,
          onLongPress: onLongPress,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(22)),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
          leading: CoverImage(
            url: progress.manga.coverUrl256,
            headers: progress.manga.coverHeaders,
            width: 52,
            height: 74,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  progress.manga.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (newChapters > 0) ...[
                const SizedBox(width: 6),
                NewChapterBadge(count: newChapters),
              ],
            ],
          ),
          subtitle: Text(
            '${progress.chapterTitle} · ${viewed ? 'Visto' : 'Leído'} $time',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: trailing,
        ),
      ),
    );
  }

  String _timeAgo(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return 'ahora';
    if (difference.inHours < 1) return 'hace ${difference.inMinutes} min';
    if (difference.inDays < 1) return 'hace ${difference.inHours} h';
    if (difference.inDays < 30) return 'hace ${difference.inDays} d';
    return '${date.day}/${date.month}/${date.year}';
  }
}

class _ViewedSwipeBackground extends StatelessWidget {
  const _ViewedSwipeBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.28),
        borderRadius: const BorderRadius.all(Radius.circular(22)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.visibility, size: 20),
          SizedBox(width: 8),
          Text('Visto', style: TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _RestoreSwipeBackground extends StatelessWidget {
  const _RestoreSwipeBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: const BorderRadius.all(Radius.circular(22)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.undo, size: 20),
          SizedBox(width: 8),
          Text('Devolver', style: TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _ChapterListSheet extends ConsumerWidget {
  const _ChapterListSheet({required this.progress});

  final ReadingProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final library = ref.watch(libraryProvider);
    final language = progress.language.isNotEmpty
        ? progress.language
        : settings.chapterLanguage;
    final query = ChapterQuery(mangaId: progress.manga.id, language: language);
    final chaptersValue = ref.watch(chaptersProvider(query));
    final read = library.readFor(progress.manga.id);
    final languageLabel =
        AppConstants.chapterLanguageLabels[language] ??
        (language.isEmpty ? 'Todos los idiomas' : language.toUpperCase());

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0B1C14),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            progress.manga.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Capítulos · $languageLabel',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: chaptersValue.when(
                  loading: () =>
                      const AppLoadingView(message: 'Cargando capítulos…'),
                  error: (error, _) => AppErrorView(
                    error: error,
                    onRetry: () => ref.invalidate(chaptersProvider(query)),
                  ),
                  data: (chapters) {
                    if (chapters.isEmpty) {
                      return const AppEmptyView(
                        icon: Icons.menu_book_outlined,
                        title: 'Sin capítulos',
                        message: 'No hay capítulos disponibles en este idioma.',
                      );
                    }
                    final ordered = sortChapters(
                      chapters,
                      ascending: settings.chaptersAscending,
                    );
                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
                      itemCount: ordered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final chapter = ordered[index];
                        return _SheetChapterTile(
                          chapter: chapter,
                          isRead: read.contains(chapter.id),
                          isCurrent: chapter.id == progress.chapterId,
                          onTap: () => _openChapter(context, chapter),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openChapter(BuildContext context, Chapter chapter) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(
      '/manga/${Uri.encodeComponent(progress.manga.id)}/read/'
      '${Uri.encodeComponent(chapter.id)}'
      '?lang=${Uri.encodeComponent(chapter.translatedLanguage)}',
    );
  }
}

class _SheetChapterTile extends StatelessWidget {
  const _SheetChapterTile({
    required this.chapter,
    required this.isRead,
    required this.isCurrent,
    required this.onTap,
  });

  final Chapter chapter;
  final bool isRead;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final details = <String>[
      if (chapter.volume != null) 'Vol. ${chapter.volume}',
      if (chapter.translatedLanguage.isNotEmpty) chapter.languageLabel,
      if (chapter.isExternal)
        'Externo'
      else if (chapter.pages > 0)
        '${chapter.pages} págs.',
    ].join(' · ');

    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      blurSigma: 0,
      child: ListTile(
        onTap: onTap,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        leading: Icon(
          isCurrent
              ? Icons.play_circle
              : isRead
              ? Icons.check_circle
              : Icons.menu_book_outlined,
          color: isCurrent || isRead ? primary : Colors.white38,
        ),
        title: Text(
          chapter.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: isCurrent || !isRead
                ? FontWeight.w600
                : FontWeight.w400,
            color: isRead && !isCurrent ? Colors.white54 : Colors.white,
          ),
        ),
        subtitle: details.isEmpty ? null : Text(details),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

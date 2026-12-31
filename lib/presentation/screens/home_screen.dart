import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/manga.dart';
import '../../data/models/mihon_extension.dart';
import '../../data/models/reading_progress.dart';
import '../providers/app_providers.dart';
import '../providers/local_library_provider.dart';
import '../providers/offline_provider.dart';
import '../providers/updates_provider.dart';
import '../widgets/cover_image.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/manga_card.dart';
import '../widgets/new_chapter_badge.dart';
import '../widgets/state_views.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final library = ref.watch(libraryProvider);
    final extensionsValue = ref.watch(mihonExtensionsProvider);
    final updates = ref.watch(mangaUpdatesProvider).valueOrNull ?? const {};
    final offline = ref.watch(offlineModeProvider);
    final imported = ref.watch(localLibraryProvider).valueOrNull ?? const [];

    bool visible(Manga manga) =>
        (manga.isLocal || (manga.isMihon && !offline)) &&
        settings.allowsContentRating(manga.contentRating) &&
        (settings.adultSectionUnlocked || !manga.isAdultContent);

    final favorites = library.favorites.where(visible).toList(growable: false);
    final hiddenKeys = library.hiddenHistory;
    final hiddenMangaIds = library.hiddenMangaIds;
    final history = library.history
        .where(
          (progress) =>
              visible(progress.manga) &&
              !hiddenKeys.contains(progress.key) &&
              !hiddenMangaIds.contains(progress.manga.id) &&
              !library.isCaughtUpHidden(
                progress.manga.id,
                hasNewChapters:
                    updates[progress.manga.id]?.hasNewChapters ?? false,
              ),
        )
        .toList(growable: false);
    final continueReading = _continueReading(history);
    final hasExtensions =
        (extensionsValue.valueOrNull ?? const <MihonExtension>[]).isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hola, lector'),
            Text(
              '¿Qué vas a leer hoy?',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: Colors.white54,
              ),
            ),
          ],
        ),
        actions: [
          GlassIconButton(
            tooltip: 'Explorar',
            onPressed: () => context.go('/explore'),
            icon: Icons.search,
          ),
          GlassIconButton(
            tooltip: 'Extensiones',
            onPressed: () => context.push('/extensions'),
            icon: Icons.extension_outlined,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 12),
            child: GestureDetector(
              onTap: () => context.go('/settings'),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF6EE7B7), Color(0xFF10B981)],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 21,
                  color: Color(0xFF04140D),
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.read(mihonSourceProvider).clearCaches();
          ref.invalidate(mihonExtensionsProvider);
          ref.invalidate(mangaUpdatesProvider);
          try {
            await ref.read(mihonExtensionsProvider.future);
          } catch (_) {
            // La sección de fuentes muestra su propio error.
          }
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 128),
          children: [
            if (offline)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _OfflineBanner(
                  onDisable: settings.offlineMode
                      ? () => ref
                            .read(settingsProvider.notifier)
                            .setOfflineMode(false)
                      : null,
                ),
              ),
            if (updates.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _UpdatesBanner(
                  count: updates.length,
                  onTap: () => context.go('/library'),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: _LocalLibraryCard(
                count: imported.length,
                onTap: () => context.push('/local'),
              ),
            ),
            if (continueReading.isNotEmpty) ...[
              _SectionHeader(
                title: 'Continuar leyendo',
                icon: Icons.play_circle_outline,
                count: continueReading.length,
              ),
              for (final progress in continueReading.take(10))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Dismissible(
                    key: ValueKey('home-continue-${progress.key}'),
                    direction: DismissDirection.endToStart,
                    background: const _ViewedSwipeBackground(),
                    onDismissed: (_) => _markViewed(context, ref, progress),
                    child: _ContinueTile(
                      progress: progress,
                      update: updates[progress.manga.id],
                      onTap: () => _openReader(context, progress),
                    ),
                  ),
                ),
            ],
            if (offline && imported.isNotEmpty) ...[
              _SectionHeader(
                title: 'Disponibles sin internet',
                icon: Icons.offline_pin_outlined,
                count: imported.length,
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.5,
                ),
                itemCount: imported.length,
                itemBuilder: (context, index) {
                  final manga = imported[index].manga;
                  return MangaGridCard(
                    manga: manga,
                    onTap: () =>
                        context.push('/manga/${Uri.encodeComponent(manga.id)}'),
                  );
                },
              ),
            ],
            if (favorites.isNotEmpty) ...[
              _SectionHeader(
                title: 'Favoritos',
                icon: Icons.favorite_border,
                count: favorites.length,
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.5,
                ),
                itemCount: favorites.length,
                itemBuilder: (context, index) {
                  final manga = favorites[index];
                  return MangaGridCard(
                    manga: manga,
                    newChapters: updates[manga.id]?.newChapters ?? 0,
                    onTap: () =>
                        context.push('/manga/${Uri.encodeComponent(manga.id)}'),
                    onRemove: () => ref
                        .read(libraryProvider.notifier)
                        .removeFavorite(manga.id),
                  );
                },
              ),
            ],
            // Los apartados de bienvenida desaparecen en cuanto hay
            // extensiones instaladas; Inicio pasa a mostrar sólo lecturas.
            if (!hasExtensions && !offline) ...[
              if (continueReading.isEmpty && favorites.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _WelcomeCard(),
                ),
              const _SectionHeader(
                title: 'Disponible ahora',
                icon: Icons.auto_awesome_outlined,
              ),
              _SourceSection(value: extensionsValue),
            ],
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

  void _openReader(BuildContext context, ReadingProgress progress) {
    context.push(
      '/manga/${Uri.encodeComponent(progress.manga.id)}/read/'
      '${Uri.encodeComponent(progress.chapterId)}'
      '?lang=${Uri.encodeComponent(progress.language)}',
    );
  }

  Future<void> _markViewed(
    BuildContext context,
    WidgetRef ref,
    ReadingProgress progress,
  ) async {
    await ref.read(libraryProvider.notifier).markAsViewed(progress);
    if (!context.mounted) return;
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
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({this.onDisable});

  /// `null` cuando el modo se debe a la falta de conexión.
  final VoidCallback? onDisable;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      blurSigma: 0,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(
            Icons.wifi_off_rounded,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              onDisable == null
                  ? 'No hay conexión. Puedes leer tus mangas importados.'
                  : 'Modo sin internet activado.',
            ),
          ),
          if (onDisable != null)
            TextButton(onPressed: onDisable, child: const Text('Desactivar')),
        ],
      ),
    );
  }
}

class _LocalLibraryCard extends StatelessWidget {
  const _LocalLibraryCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      blurSigma: 16,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF6EE7B7), Color(0xFF10B981)],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.26),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.30),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.folder_copy_outlined,
                  size: 22,
                  color: Color(0xFF04140D),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Leer sin internet',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      count == 0
                          ? 'Importa carpetas, PDF o CBZ'
                          : '$count manga(s) importado(s)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary.withValues(alpha: 0.18),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.34),
                  ),
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 19,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdatesBanner extends StatelessWidget {
  const _UpdatesBanner({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      blurSigma: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.new_releases_outlined, color: primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  count == 1
                      ? '1 manga con capítulos nuevos'
                      : '$count mangas con capítulos nuevos',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(26)),
      blurSigma: 16,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Empieza con una extensión',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Descarga el APK de una fuente Mihon/Tachiyomi y añádela desde '
            'Extensiones. Después podrás buscar y leer desde aquí.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          _WhitePillButton(
            label: 'Abrir extensiones',
            icon: Icons.extension_outlined,
            onPressed: () => context.push('/extensions'),
          ),
        ],
      ),
    );
  }
}

/// Botón pill blanca con flecha, inspirado en el CTA del diseño Knowledge Hub.
class _WhitePillButton extends StatelessWidget {
  const _WhitePillButton({
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 19, color: const Color(0xFF04140D)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF04140D),
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 20,
                color: Color(0xFF04140D),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon, this.count});

  final String title;
  final IconData icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primary.withValues(alpha: 0.38),
                  primary.withValues(alpha: 0.10),
                ],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (count != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: primary.withValues(alpha: 0.28)),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ContinueTile extends StatelessWidget {
  const _ContinueTile({
    required this.progress,
    required this.onTap,
    this.update,
  });

  final ReadingProgress progress;
  final MangaUpdateInfo? update;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(22)),
      blurSigma: 12,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CoverImage(
                url: progress.manga.coverUrl256,
                headers: progress.manga.coverHeaders,
                width: 46,
                height: 66,
                borderRadius: const BorderRadius.all(Radius.circular(11)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            progress.manga.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (update?.hasNewChapters == true) ...[
                          const SizedBox(width: 6),
                          NewChapterBadge(count: update!.newChapters),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      progress.chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.colorScheme.primary,
                      const Color(0xFF059669),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.32),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Color(0xFF04140D),
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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

class _SourceSection extends ConsumerWidget {
  const _SourceSection({required this.value});

  final AsyncValue<List<MihonExtension>> value;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return value.when(
      loading: () => const SizedBox(
        height: 140,
        child: AppLoadingView(message: 'Leyendo extensiones…'),
      ),
      error: (error, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: AppErrorView(
          error: error,
          compact: true,
          onRetry: () => ref.invalidate(mihonExtensionsProvider),
        ),
      ),
      data: (extensions) {
        final entries = <({MihonExtension extension, MihonSourceInfo source})>[
          for (final extension in extensions)
            for (final source in extension.sources)
              (extension: extension, source: source),
        ];
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GlassSurface(
              borderRadius: const BorderRadius.all(Radius.circular(24)),
              blurSigma: 14,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No hay fuentes instaladas',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Descarga un APK de extensión y añádelo desde '
                    '"Instalar desde Descargas".',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: () => context.push('/extensions'),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Instalar extensión'),
                  ),
                ],
              ),
            ),
          );
        }

        entries.sort((a, b) {
          final hentaiA = isAdultOnlyMihonSource(a.extension, a.source);
          final hentaiB = isAdultOnlyMihonSource(b.extension, b.source);
          if (hentaiA != hentaiB) return hentaiA ? 1 : -1;
          return a.source.name.toLowerCase().compareTo(
            b.source.name.toLowerCase(),
          );
        });

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisExtent: 172,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return _SourceCard(
              extension: entry.extension,
              source: entry.source,
              onTap: () =>
                  _openSource(context, ref, entry.extension, entry.source),
            );
          },
        );
      },
    );
  }

  void _openSource(
    BuildContext context,
    WidgetRef ref,
    MihonExtension extension,
    MihonSourceInfo source,
  ) {
    final hentai = isAdultOnlyMihonSource(extension, source);
    if (hentai) {
      final settings = ref.read(settingsProvider);
      if (!settings.ageConfirmed || !settings.adultSectionUnlocked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Activa la sección +18 en Ajustes para abrir esta fuente.',
            ),
          ),
        );
        return;
      }
    }

    final language = isEnglishMihonSource(source) ? 'en' : 'es';
    final query =
        'source=${Uri.encodeQueryComponent(source.sourceId)}&lang=$language';
    if (hentai) {
      context.push('/explore/adult?$query');
    } else {
      context.go('/explore?$query');
    }
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.extension,
    required this.source,
    required this.onTap,
  });

  final MihonExtension extension;
  final MihonSourceInfo source;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hentai = isAdultOnlyMihonSource(extension, source);
    final primary = theme.colorScheme.primary;
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      blurSigma: 16,
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 7),
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        primary.withValues(alpha: 0.44),
                        primary.withValues(alpha: 0.12),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.22),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    size: 19,
                    color: Colors.white,
                  ),
                ),
                if (hentai)
                  Positioned(
                    top: -2,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.error,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFF06120D),
                          width: 1.2,
                        ),
                      ),
                      child: const Text(
                        '+18',
                        style: TextStyle(
                          fontSize: 7.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              source.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              extension.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 8.5,
                color: Colors.white.withValues(alpha: 0.50),
              ),
            ),
            const Spacer(),
            _Badge(label: source.languageLabel),
            const SizedBox(height: 6),
            Container(
              height: 28,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [primary, const Color(0xFF059669)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.26),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Abrir',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF04140D),
                    ),
                  ),
                  SizedBox(width: 3),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 13,
                    color: Color(0xFF04140D),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.20),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: Colors.white70,
        ),
      ),
    );
  }
}

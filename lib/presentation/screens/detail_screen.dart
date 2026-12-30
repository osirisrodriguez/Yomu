import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/api_exception.dart';
import '../../core/utils/chapter_order.dart';
import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/metadata.dart';
import '../../data/models/reading_progress.dart';
import '../../domain/models/chapter_query.dart';
import '../../domain/models/manga_search_query.dart';
import '../../domain/models/manga_type.dart';
import '../providers/app_providers.dart';
import '../providers/detail_providers.dart';
import '../providers/updates_provider.dart';
import '../widgets/cover_image.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.mangaId});

  final String mangaId;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  late String _language;
  late bool _ascending;
  bool _descriptionExpanded = false;
  bool _autoResolving = false;
  bool _openingRecommendation = false;

  /// Evita bucles si una obra antigua ya no existe en la extensión.
  static final Set<String> _autoResolveTried = <String>{};

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _language = settings.chapterLanguage;
    _ascending = settings.chaptersAscending;
  }

  @override
  Widget build(BuildContext context) {
    final mangaValue = ref.watch(mangaProvider(widget.mangaId));
    // Se observa aqu�� para que los metadatos empiecen en paralelo con los
    // detalles de la extensi��n, sin esperar a que esta termine.
    final metadataValue = ref.watch(mangaMetadataProvider(widget.mangaId));

    return mangaValue.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const AppLoadingView(message: 'Cargando manga…'),
      ),
      error: (error, _) {
        _scheduleAutoResolve(error);
        return Scaffold(
          appBar: AppBar(),
          body: AppErrorView(
            error: error,
            onRetry: () {
              _autoResolveTried.remove(widget.mangaId);
              ref.invalidate(mangaProvider(widget.mangaId));
            },
          ),
        );
      },
      data: (manga) => _buildDetail(manga, metadataValue),
    );
  }

  /// Algunas entradas guardadas (recomendaciones, historial o favoritos
  /// antiguos) conservan una URL que la extensión ya no reconoce y responde
  /// "Manga no encontrado". En ese caso buscamos la obra por título en la
  /// misma extensión y abrimos el resultado actualizado.
  void _scheduleAutoResolve(Object error) {
    if (widget.mangaId.startsWith('local:')) return;
    if (_autoResolving || isOfflineError(error)) return;
    if (!_autoResolveTried.add(widget.mangaId)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _autoResolveByTitle();
    });
  }

  Future<void> _autoResolveByTitle() async {
    if (_autoResolving || !mounted) return;
    final repository = ref.read(mangaRepositoryProvider);
    final preview = repository.preview(widget.mangaId);
    final sourceKey = preview?.mihonSourceKey;
    final title = preview?.title.trim() ?? '';
    if (preview == null || sourceKey == null || title.isEmpty) return;

    _autoResolving = true;
    try {
      final settings = ref.read(settingsProvider);
      final page = await repository.search(
        MangaSearchQuery(
          title: title,
          sourceId: sourceKey,
          contentRatings: settings.effectiveContentRatings,
          limit: 12,
          hideSexualMinors: settings.hideSexualMinors,
        ),
      );
      final match = _bestTitleMatch(page.items, title);
      if (!mounted || match == null || match.id == widget.mangaId) return;
      _autoResolveTried.add(match.id);
      context.pushReplacement('/manga/${Uri.encodeComponent(match.id)}');
    } catch (_) {
      // Se mantiene la vista de error original.
    } finally {
      _autoResolving = false;
    }
  }

  Future<void> _openRemoteRecommendation(
    Manga manga,
    MetadataRecommendation recommendation,
  ) async {
    if (_openingRecommendation) return;
    _openingRecommendation = true;
    final sourceKey = manga.mihonSourceKey;
    try {
      if (sourceKey != null) {
        final settings = ref.read(settingsProvider);
        final page = await ref
            .read(mangaRepositoryProvider)
            .search(
              MangaSearchQuery(
                title: recommendation.title,
                sourceId: sourceKey,
                contentRatings: settings.effectiveContentRatings,
                limit: 12,
                hideSexualMinors: settings.hideSexualMinors,
              ),
            );
        final match = _bestTitleMatch(page.items, recommendation.title);
        if (mounted && match != null) {
          context.push('/manga/${Uri.encodeComponent(match.id)}');
          return;
        }
      }
    } catch (_) {
      // Si la búsqueda falla, se abre Explorar como respaldo.
    } finally {
      _openingRecommendation = false;
    }
    if (!mounted) return;
    final query = Uri.encodeComponent(recommendation.title);
    final source = sourceKey == null
        ? ''
        : '&source=${Uri.encodeComponent(sourceKey)}';
    context.go('/explore?q=$query$source');
  }

  Widget _buildDetail(Manga manga, AsyncValue<MangaMetadata> metadataValue) {
    final settings = ref.watch(settingsProvider);
    final library = ref.watch(libraryProvider);
    final update = ref.watch(mangaUpdatesProvider).valueOrNull?[manga.id];
    final isFavorite = library.isFavoriteManga(manga);
    final duplicates = library.duplicatesFor(manga);
    final isAtsumaru = manga.isAtsumaru;
    final isMihon = manga.isMihon;
    final isLocal = manga.isLocal;
    final manualType = library.mangaTypeFor(manga.id);
    final mangaType = manualType ?? detectMangaType(manga);
    final mangaHistoryKeys = [...library.history, ...library.viewed]
        .where((progress) => progress.manga.id == manga.id)
        .map((progress) => progress.key)
        .toList(growable: false);
    final isHistoryHidden =
        library.hiddenMangaIds.contains(manga.id) ||
        (mangaHistoryKeys.isNotEmpty &&
            mangaHistoryKeys.every(library.hiddenHistory.contains));
    final availableLanguages = manga.availableTranslatedLanguages
        .where((language) => language.isNotEmpty)
        .toList(growable: false);
    final chapterLanguage = isAtsumaru
        ? 'en'
        : (isMihon &&
              _language.isNotEmpty &&
              availableLanguages.isNotEmpty &&
              !availableLanguages.contains(_language))
        ? availableLanguages.first
        : _language;
    final chaptersValue = ref.watch(
      chaptersProvider(
        ChapterQuery(mangaId: manga.id, language: chapterLanguage),
      ),
    );

    final loadedChapters = chaptersValue.valueOrNull ?? const <Chapter>[];
    final readChapters = library.readFor(manga.id);
    final readCount = loadedChapters
        .where((chapter) => readChapters.contains(chapter.id))
        .length;
    ReadingProgress? lastProgress;
    for (final progress in [...library.history, ...library.viewed]) {
      if (progress.manga.id == manga.id) {
        lastProgress = progress;
        break;
      }
    }
    final resume = lastProgress;

    final genres = manga.tags.where((tag) => tag.isGenre).toList();
    final languages = isAtsumaru
        ? const ['en']
        : isMihon
        ? (<String>{'', ...availableLanguages, _language}.toList()..sort())
        : (<String>{
            '',
            ...manga.availableTranslatedLanguages,
            settings.chapterLanguage,
            _language,
          }.toList()..sort());

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 300,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            leading: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: GlassIconButton(
                tooltip: 'Volver',
                onPressed: () => context.pop(),
                icon: Icons.arrow_back,
              ),
            ),
            actions: [
              GlassIconButton(
                tooltip: isFavorite
                    ? 'Quitar de favoritos'
                    : 'Añadir a favoritos',
                onPressed: () => _toggleFavorite(manga, isFavorite, duplicates),
                icon: isFavorite ? Icons.favorite : Icons.favorite_border,
                color: isFavorite ? Colors.pinkAccent : Colors.white,
              ),
              if (mangaHistoryKeys.isNotEmpty) ...[
                const SizedBox(width: 8),
                GlassIconButton(
                  tooltip: isHistoryHidden
                      ? 'Mostrar en el historial'
                      : 'Ocultar del historial',
                  onPressed: () {
                    ref
                        .read(libraryProvider.notifier)
                        .setMangaHistoryHidden(manga.id, !isHistoryHidden);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isHistoryHidden
                              ? 'Manga visible en el historial'
                              : 'Manga oculto del historial',
                        ),
                      ),
                    );
                  },
                  icon: isHistoryHidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: isHistoryHidden
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white70,
                ),
              ],
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: resume == null ? null : () => _resumeReading(resume),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CoverImage(
                      url: manga.coverUrl512,
                      headers: manga.coverHeaders,
                      borderRadius: BorderRadius.zero,
                      fit: BoxFit.cover,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x22000000),
                            Color(0xCC07150F),
                            Color(0xFF07150F),
                          ],
                          stops: [0.0, 0.72, 1.0],
                        ),
                      ),
                    ),
                    if (resume != null)
                      Positioned(
                        left: 16,
                        bottom: 18,
                        child: IgnorePointer(
                          child: _ResumeCoverBadge(label: resume.chapterTitle),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    manga.title,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    manga.authorOrArtist,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: Colors.white60),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _InfoChip(icon: Icons.circle, label: manga.statusLabel),
                      _InfoChip(
                        icon: Icons.translate,
                        label: manga.originalLanguage.isEmpty
                            ? 'Idioma original —'
                            : (AppConstants.originalLanguageLabels[manga
                                      .originalLanguage] ??
                                  manga.originalLanguage),
                      ),
                      if (manga.year != null)
                        _InfoChip(
                          icon: Icons.calendar_today_outlined,
                          label: '${manga.year}',
                        ),
                      _InfoChip(
                        icon: Icons.shield_outlined,
                        label:
                            AppConstants.contentRatingLabels[manga
                                .contentRating] ??
                            manga.contentRating,
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Clasificar manga',
                        onSelected: (value) => _setMangaType(manga, value),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'auto',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(child: Text('Automático')),
                                if (manualType == null)
                                  const Icon(Icons.check, size: 18),
                              ],
                            ),
                          ),
                          for (final type in MangaType.values)
                            PopupMenuItem(
                              value: type.name,
                              child: Row(
                                children: [
                                  const Icon(Icons.category_outlined, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(type.label)),
                                  if (manualType == type)
                                    const Icon(Icons.check, size: 18),
                                ],
                              ),
                            ),
                        ],
                        child: _InfoChip(
                          icon: Icons.category_outlined,
                          label:
                              'Tipo: ${mangaType?.label ?? 'Sin clasificar'}',
                        ),
                      ),
                      if (isLocal)
                        const _InfoChip(
                          icon: Icons.folder_open_outlined,
                          label: 'Importado',
                        ),
                      if (isAtsumaru)
                        const _InfoChip(icon: Icons.public, label: 'Atsumaru'),
                      if (update != null)
                        _InfoChip(
                          icon: Icons.new_releases_outlined,
                          label: update.newChapters > 1
                              ? '${update.newChapters} capítulos nuevos'
                              : 'Nuevo capítulo',
                        ),
                    ],
                  ),
                  if (duplicates.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _DuplicateLibraryNotice(
                      duplicates: duplicates,
                      onOpen: (duplicate) => context.push(
                        '/manga/${Uri.encodeComponent(duplicate.id)}',
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _MetadataSection(
                    value: metadataValue,
                    onRetry: () =>
                        ref.invalidate(mangaMetadataProvider(manga.id)),
                  ),
                  if (genres.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const _SectionTitle('Géneros'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: genres
                          .map(
                            (tag) => Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(tag.name),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ],
                  const SizedBox(height: 18),
                  const _SectionTitle('Sinopsis'),
                  const SizedBox(height: 8),
                  GlassSurface(
                    padding: const EdgeInsets.all(14),
                    borderRadius: const BorderRadius.all(Radius.circular(20)),
                    blurSigma: 0,
                    child: _ExpandableDescription(
                      text: manga.description.isEmpty
                          ? 'Sin sinopsis disponible.'
                          : manga.description,
                      expanded: _descriptionExpanded,
                      onToggle: () => setState(
                        () => _descriptionExpanded = !_descriptionExpanded,
                      ),
                    ),
                  ),
                  ..._buildCharacters(metadataValue.valueOrNull),
                  ..._buildRecommendations(
                    context,
                    manga,
                    library,
                    metadataValue.valueOrNull,
                  ),
                  ..._buildReviews(metadataValue.valueOrNull),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _SectionTitle('Capítulos'),
                          if (loadedChapters.isNotEmpty)
                            Text(
                              '$readCount de ${loadedChapters.length} leídos',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: _ascending
                            ? 'Orden descendente'
                            : 'Orden ascendente',
                        onPressed: () {
                          final value = !_ascending;
                          setState(() => _ascending = value);
                          ref
                              .read(settingsProvider.notifier)
                              .setChaptersAscending(value);
                        },
                        icon: Icon(
                          _ascending
                              ? Icons.arrow_upward
                              : Icons.arrow_downward,
                        ),
                      ),
                      if (isLocal)
                        const Chip(
                          avatar: Icon(Icons.folder_open_outlined, size: 16),
                          label: Text('Local'),
                        )
                      else if (isAtsumaru)
                        const Chip(
                          avatar: Icon(Icons.translate, size: 16),
                          label: Text('Inglés'),
                        )
                      else
                        PopupMenuButton<String>(
                          tooltip: 'Idioma de capítulos',
                          initialValue: chapterLanguage,
                          onSelected: (value) =>
                              setState(() => _language = value),
                          itemBuilder: (context) => languages
                              .map(
                                (code) => PopupMenuItem(
                                  value: code,
                                  child: Text(
                                    AppConstants.chapterLanguageLabels[code] ??
                                        code.toUpperCase(),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                          child: Chip(
                            avatar: const Icon(Icons.translate, size: 16),
                            label: Text(
                              AppConstants
                                      .chapterLanguageLabels[chapterLanguage] ??
                                  chapterLanguage.toUpperCase(),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ),
          _buildChapterSliver(
            manga,
            chaptersValue,
            library.readFor(manga.id),
            chapterLanguage,
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  Widget _buildChapterSliver(
    Manga manga,
    AsyncValue<List<Chapter>> chaptersValue,
    Set<String> readChapters,
    String language,
  ) {
    return chaptersValue.when(
      loading: () => SliverList.builder(
        itemCount: 5,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 14),
              Expanded(child: Text('Cargando capítulos…')),
            ],
          ),
        ),
      ),
      error: (error, _) => SliverToBoxAdapter(
        child: AppErrorView(
          error: error,
          compact: true,
          onRetry: () => ref.invalidate(
            chaptersProvider(
              ChapterQuery(mangaId: manga.id, language: language),
            ),
          ),
        ),
      ),
      data: (chapters) {
        if (chapters.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: AppEmptyView(
                icon: Icons.menu_book_outlined,
                title: 'Sin capítulos',
                message: manga.isAtsumaru
                    ? 'Atsumaru no tiene capítulos disponibles para este '
                          'manga.'
                    : 'No hay capítulos en este idioma. Prueba con otro '
                          'idioma.',
                action: manga.isAtsumaru || _language.isEmpty
                    ? null
                    : FilledButton.tonalIcon(
                        onPressed: () => setState(() => _language = ''),
                        icon: const Icon(Icons.translate),
                        label: const Text('Ver todos los idiomas'),
                      ),
              ),
            ),
          );
        }
        final ordered = sortChapters(chapters, ascending: _ascending);
        return SliverList.builder(
          itemCount: ordered.length,
          itemBuilder: (context, index) {
            final chapter = ordered[index];
            final isRead = readChapters.contains(chapter.id);
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: GlassSurface(
                borderRadius: const BorderRadius.all(Radius.circular(20)),
                blurSigma: 0,
                child: _ChapterTile(
                  chapter: chapter,
                  isRead: isRead,
                  onTap: () {
                    if (chapter.isExternal) {
                      _openExternal(chapter);
                      return;
                    }
                    context.push(
                      '/manga/${Uri.encodeComponent(manga.id)}/read/'
                      '${Uri.encodeComponent(chapter.id)}'
                      '?lang=${Uri.encodeComponent(chapter.translatedLanguage)}',
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _setMangaType(Manga manga, String value) async {
    MangaType? type;
    if (value != 'auto') {
      for (final candidate in MangaType.values) {
        if (candidate.name == value) {
          type = candidate;
          break;
        }
      }
    }
    await ref.read(libraryProvider.notifier).setMangaType(manga.id, type);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          type == null
              ? 'Clasificación automática restaurada'
              : 'Clasificado como ${type.label}',
        ),
      ),
    );
  }

  Future<void> _toggleFavorite(
    Manga manga,
    bool isFavorite,
    List<Manga> duplicates,
  ) async {
    if (!isFavorite && duplicates.isNotEmpty) {
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Ya está en tu biblioteca'),
          content: Text(
            'Este manga ya está guardado desde otra extensión:\n\n'
            '${duplicates.take(3).map((item) => '• ${item.title}').join('\n')}'
            '${duplicates.length > 3 ? '\n• …' : ''}\n\n'
            '¿Quieres añadirlo también como favorito?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('open'),
              child: const Text('Ver el existente'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop('add'),
              child: const Text('Añadir igualmente'),
            ),
          ],
        ),
      );
      if (!mounted || action == null) return;
      if (action == 'open') {
        context.push('/manga/${Uri.encodeComponent(duplicates.first.id)}');
        return;
      }
    }

    await ref.read(libraryProvider.notifier).toggleFavorite(manga);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isFavorite ? 'Eliminado de favoritos' : 'Añadido a favoritos',
        ),
      ),
    );
  }

  Future<void> _openExternal(Chapter chapter) async {
    final url = chapter.externalUrl;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir el enlace externo.')),
    );
  }

  void _resumeReading(ReadingProgress progress) {
    context.push(
      '/manga/${Uri.encodeComponent(progress.manga.id)}/read/'
      '${Uri.encodeComponent(progress.chapterId)}'
      '?lang=${Uri.encodeComponent(progress.language)}',
    );
  }

  List<Widget> _buildCharacters(MangaMetadata? metadata) {
    final characters = metadata?.anilist?.characters ?? const [];
    if (characters.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      const _SectionTitle('Personajes'),
      const SizedBox(height: 10),
      SizedBox(
        height: 128,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: characters.length,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            final character = characters[index];
            return SizedBox(
              width: 74,
              child: Column(
                children: [
                  ClipOval(
                    child: CoverImage(
                      url: character.imageUrl,
                      width: 64,
                      height: 64,
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    character.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildRecommendations(
    BuildContext context,
    Manga manga,
    LibraryState library,
    MangaMetadata? metadata,
  ) {
    final remote =
        metadata?.anilist?.recommendations ?? const <MetadataRecommendation>[];
    final local = _localRecommendations(manga, library);
    if (remote.isEmpty && local.isEmpty) return const [];

    final cards = <Widget>[
      for (final recommendation in remote)
        _RecommendationCard(
          title: recommendation.title,
          coverUrl: recommendation.coverUrl,
          onTap: () => _openRemoteRecommendation(manga, recommendation),
        ),
      for (final item in local)
        _RecommendationCard(
          title: item.title,
          coverUrl: item.coverUrl256,
          coverHeaders: item.coverHeaders,
          onTap: () => context.push('/manga/${Uri.encodeComponent(item.id)}'),
        ),
    ];

    return [
      const SizedBox(height: 24),
      const _SectionTitle('Recomendaciones'),
      const SizedBox(height: 10),
      SizedBox(
        height: 190,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: cards.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) =>
              SizedBox(width: 106, child: cards[index]),
        ),
      ),
    ];
  }

  /// Si AniList no devuelve recomendaciones (o falla), se sugieren mangas de
  /// la biblioteca que comparten géneros con el manga abierto.
  List<Manga> _localRecommendations(Manga manga, LibraryState library) {
    final genres = {
      for (final tag in manga.tags)
        if (tag.isGenre) tag.name.trim().toLowerCase(),
    }..remove('');
    if (genres.isEmpty) return const [];

    final duplicateIds = library
        .duplicatesFor(manga)
        .map((item) => item.id)
        .toSet();
    final candidates = <String, Manga>{};
    for (final candidate in [
      ...library.favorites,
      ...library.history.map((progress) => progress.manga),
      ...library.viewed.map((progress) => progress.manga),
    ]) {
      if (candidate.id == manga.id) continue;
      if (candidate.isAdultContent) continue;
      if (duplicateIds.contains(candidate.id)) continue;
      candidates[candidate.id] = candidate;
    }

    final scored = <({Manga manga, int score})>[];
    for (final candidate in candidates.values) {
      final score = candidate.tags
          .where(
            (tag) =>
                tag.isGenre && genres.contains(tag.name.trim().toLowerCase()),
          )
          .length;
      if (score > 0) scored.add((manga: candidate, score: score));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(10).map((entry) => entry.manga).toList(growable: false);
  }

  List<Widget> _buildReviews(MangaMetadata? metadata) {
    final reviews = metadata?.jikan?.reviews ?? const [];
    if (reviews.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      const _SectionTitle('Reseñas de MyAnimeList'),
      const SizedBox(height: 8),
      for (final review in reviews.take(2))
        GlassSurface(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          borderRadius: const BorderRadius.all(Radius.circular(20)),
          blurSigma: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.format_quote, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    review.author,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const Spacer(),
                  if (review.score != null)
                    Text(
                      '${review.score!.toStringAsFixed(0)}/10',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                review.snippet,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
    ];
  }
}

/// Devuelve el resultado cuyo título (o título alternativo) coincide con
/// [title]. No recurre al primer resultado para no abrir una obra equivocada.
Manga? _bestTitleMatch(List<Manga> items, String title) {
  String normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  bool same(String a, String b) {
    final left = normalize(a);
    final right = normalize(b);
    if (left.isEmpty || right.isEmpty) return false;
    if (left == right) return true;
    if (left.length < 4 || right.length < 4) return false;
    return left.contains(right) || right.contains(left);
  }

  for (final item in items) {
    if (same(item.title, title)) return item;
  }
  for (final item in items) {
    if (item.altTitles.any((alt) => same(alt, title))) return item;
  }
  return null;
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.title,
    required this.coverUrl,
    required this.onTap,
    this.coverHeaders = const {},
  });

  final String title;
  final String? coverUrl;
  final Map<String, String> coverHeaders;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: CoverImage(url: coverUrl, headers: coverHeaders),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _DuplicateLibraryNotice extends StatelessWidget {
  const _DuplicateLibraryNotice({
    required this.duplicates,
    required this.onOpen,
  });

  final List<Manga> duplicates;
  final ValueChanged<Manga> onOpen;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      blurSigma: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.library_books_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'También está en tu biblioteca',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Ya tienes este manga guardado desde otra extensión general.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final duplicate in duplicates)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.open_in_new, size: 15),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      duplicate.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  onPressed: () => onOpen(duplicate),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResumeCoverBadge extends StatelessWidget {
  const _ResumeCoverBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.play_arrow_rounded,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              'Continuar · $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.11),
            Colors.white.withValues(alpha: 0.035),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _MetadataSection extends StatelessWidget {
  const _MetadataSection({required this.value, required this.onRetry});

  final AsyncValue<MangaMetadata> value;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (value.isLoading) {
      return Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(
            'Cargando metadatos…',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    }

    final metadata = value.valueOrNull;
    if (metadata == null) {
      return Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Text(
            'Metadatos no disponibles.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      );
    }

    final chips = <Widget>[];
    final anilist = metadata.anilist;
    final jikan = metadata.jikan;
    final mangaUpdates = metadata.mangaupdates;

    if (anilist?.bestScore != null) {
      chips.add(
        _InfoChip(
          icon: Icons.star_rounded,
          label: 'AniList ${anilist!.bestScore!.toStringAsFixed(0)}/100',
        ),
      );
    }
    if (jikan?.score != null) {
      chips.add(
        _InfoChip(
          icon: Icons.star_border_rounded,
          label: 'MAL ${jikan!.score!.toStringAsFixed(1)}',
        ),
      );
    }
    if (jikan?.rank != null) {
      chips.add(
        _InfoChip(icon: Icons.leaderboard, label: '#${jikan!.rank} MAL'),
      );
    }
    if (anilist?.trending != null && anilist!.trending! > 0) {
      chips.add(
        _InfoChip(
          icon: Icons.trending_up,
          label: 'Tendencia ${anilist.trending}',
        ),
      );
    }
    if (mangaUpdates?.latestChapter != null) {
      chips.add(
        _InfoChip(
          icon: Icons.new_releases_outlined,
          label: 'MU cap. ${mangaUpdates!.latestChapter}',
        ),
      );
    }
    if (mangaUpdates?.groups.isNotEmpty == true) {
      chips.add(
        _InfoChip(
          icon: Icons.groups_outlined,
          label: mangaUpdates!.groups.first,
        ),
      );
    }

    if (chips.isEmpty && metadata.errors.isEmpty) {
      return Text(
        'Sin puntuaciones adicionales.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chips.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: chips),
        if (metadata.errors.isNotEmpty) ...[
          if (chips.isNotEmpty) const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                chips.isNotEmpty
                    ? Icons.info_outline
                    : Icons.warning_amber_rounded,
                size: 16,
                color: chips.isNotEmpty
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : Colors.orangeAccent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  chips.isNotEmpty
                      ? 'Algunos proveedores de metadatos no respondieron.'
                      : metadata.errors.join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Reintentar')),
            ],
          ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _ExpandableDescription extends StatelessWidget {
  const _ExpandableDescription({
    required this.text,
    required this.expanded,
    required this.onToggle,
  });

  final String text;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final clean = text.replaceAll(RegExp(r'\[[^\]]*\]\([^)]*\)'), '');
    return GestureDetector(
      onTap: onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            clean.trim(),
            maxLines: expanded ? null : 6,
            overflow: expanded ? null : TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            expanded ? 'Leer menos' : 'Leer más',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterTile extends StatelessWidget {
  const _ChapterTile({
    required this.chapter,
    required this.isRead,
    required this.onTap,
  });

  final Chapter chapter;
  final bool isRead;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      if (chapter.volume != null) 'Vol. ${chapter.volume}',
      if (chapter.translatedLanguage.isNotEmpty) chapter.languageLabel,
      if (chapter.isExternal)
        'Externo'
      else if (chapter.pages > 0)
        '${chapter.pages} págs.',
      if (chapter.scanlationGroups.isNotEmpty) chapter.scanlationGroups.first,
    ].join(' · ');

    return ListTile(
      onTap: onTap,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Icon(
        isRead ? Icons.check_circle : Icons.menu_book_outlined,
        color: isRead ? Theme.of(context).colorScheme.primary : Colors.white38,
      ),
      title: Text(
        chapter.displayTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: isRead ? FontWeight.w400 : FontWeight.w600,
          color: isRead ? Colors.white54 : Colors.white,
        ),
      ),
      subtitle: details.isEmpty ? null : Text(details),
      trailing: chapter.isExternal
          ? const Icon(Icons.open_in_new, size: 18)
          : const Icon(Icons.chevron_right),
    );
  }
}

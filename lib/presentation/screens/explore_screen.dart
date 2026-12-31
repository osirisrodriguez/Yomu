import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/manga.dart';
import '../../data/models/mihon_extension.dart';
import '../../domain/models/manga_type.dart';
import '../providers/app_providers.dart';
import '../providers/explore_controller.dart';
import '../providers/offline_provider.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/manga_card.dart';
import '../widgets/mihon_filters_sheet.dart';
import '../widgets/state_views.dart';

class _OfflineView extends StatelessWidget {
  const _OfflineView();

  @override
  Widget build(BuildContext context) {
    return AppEmptyView(
      icon: Icons.wifi_off_rounded,
      title: 'Explorar necesita internet',
      message: 'Mientras tanto puedes leer los mangas que importaste.',
      action: FilledButton.icon(
        onPressed: () => context.push('/local'),
        icon: const Icon(Icons.offline_pin_outlined),
        label: const Text('Leer sin internet'),
      ),
    );
  }
}

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({
    super.key,
    this.initialQuery,
    this.initialSource,
    this.initialLanguage,
    this.section = ExploreSection.general,
  });

  final String? initialQuery;
  final String? initialSource;
  final String? initialLanguage;
  final ExploreSection section;

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  late final TextEditingController _searchController;
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;
  bool _initialSelectionScheduled = false;
  bool _initialSelectionApplied = false;
  String? _pendingSource;

  StateNotifierProvider<ExploreController, ExploreState> get _provider =>
      widget.section == ExploreSection.adult
      ? adultExploreControllerProvider
      : exploreControllerProvider;

  bool get _isAdult => widget.section == ExploreSection.adult;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery ?? '');
    _scrollController.addListener(_onScroll);
    if ((widget.initialQuery ?? '').isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(_provider.notifier).setTitle(widget.initialQuery!.trim());
      });
    }
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSource != oldWidget.initialSource ||
        widget.initialLanguage != oldWidget.initialLanguage) {
      _initialSelectionApplied = false;
      _initialSelectionScheduled = false;
      _pendingSource = null;
    }
    final query = widget.initialQuery?.trim() ?? '';
    if (query.isNotEmpty && query != oldWidget.initialQuery?.trim()) {
      _searchController.text = query;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(_provider.notifier).setTitle(query);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    // Mientras haya un error visible, no reintentar en cada evento de scroll.
    if (ref.read(_provider).error != null) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 600) {
      ref.read(_provider.notifier).loadMore();
    }
  }

  void _onQueryChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      ref.read(_provider.notifier).setTitle(value.trim());
    });
  }

  Future<void> _onTitleLongPress() async {
    if (_isAdult) return;
    final settings = ref.read(settingsProvider);
    if (!settings.ageConfirmed) {
      _showMessage(
        'Confirma tu mayoría de edad en Ajustes para abrir la sección +18.',
      );
      return;
    }
    if (!settings.adultSectionUnlocked) {
      await ref.read(settingsProvider.notifier).setAdultSectionUnlocked(true);
      if (!mounted) return;
    }
    context.push('/explore/adult');
  }

  Future<void> _hideAdultSection() async {
    await ref.read(settingsProvider.notifier).setAdultSectionUnlocked(false);
    if (!mounted) return;
    context.pop();
  }

  Future<void> _openFilters() async {
    final notifier = ref.read(_provider.notifier);
    var current = ref.read(_provider);
    if (current.extensionFilters.isEmpty && !current.filtersLoading) {
      await notifier.loadFilters();
      if (!mounted) return;
      current = ref.read(_provider);
    }
    if (!mounted) return;
    if (current.extensionFilters.isEmpty) {
      _showMessage(
        current.filtersError ??
            'Esta extensión no ofrece filtros editables. El tipo se elige '
                'con los apartados Manga / Manhwa / Manhua.',
      );
      return;
    }

    final result = await showMihonFiltersSheet(
      context,
      filters: current.extensionFilters,
      sourceName: _sourceName(current.sourceId),
    );
    if (result != null && mounted) {
      notifier.applyFilters(result);
    }
  }

  Future<void> _openTagSearch() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TagSearchSheet(provider: _provider),
    );
    if (result == null || !mounted) return;
    ref
        .read(_provider.notifier)
        .setTagFilter(result == _TagSearchSheet.allTag ? null : result);
  }

  Future<void> _classifyManga(Manga manga) async {
    final current = ref.read(libraryProvider).mangaTypeFor(manga.id);
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'Clasificar "${manga.title}"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: const Text('Automático'),
                trailing: current == null ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, 'auto'),
              ),
              for (final type in MangaType.values)
                ListTile(
                  leading: const Icon(Icons.category_outlined),
                  title: Text(type.label),
                  trailing: current == type ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, type.name),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;

    MangaType? type;
    if (selected != 'auto') {
      for (final value in MangaType.values) {
        if (value.name == selected) {
          type = value;
          break;
        }
      }
    }

    await ref.read(libraryProvider.notifier).setMangaType(manga.id, type);
    if (!mounted) return;
    _showMessage(
      type == null
          ? 'Clasificación automática restaurada'
          : 'Clasificado como ${type.label}',
    );
  }

  String _sourceName(String sourceId) {
    final extensions =
        ref.read(mihonExtensionsProvider).valueOrNull ??
        const <MihonExtension>[];
    for (final extension in extensions) {
      for (final source in extension.sources) {
        if (source.sourceId == sourceId) return source.name;
      }
    }
    return 'Extensión';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);
    final favoriteKeys = ref
        .watch(libraryProvider)
        .favorites
        .map((manga) => manga.identityKey)
        .toSet();
    final extensionsValue = ref.watch(mihonExtensionsProvider);
    final extensions = extensionsValue.valueOrNull ?? const <MihonExtension>[];
    final sources = _sourcesFor(extensions, state.language, state.adultListing);

    final offline = ref.watch(offlineModeProvider);
    if (extensionsValue.hasValue && !offline) {
      _scheduleInitialSelection(sources, extensions);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: GestureDetector(
          onLongPress: _onTitleLongPress,
          child: Text(
            _isAdult
                ? state.isYaoiListing
                      ? 'Explorar +18 · Yaoi'
                      : 'Explorar +18 · Todo'
                : 'Explorar',
          ),
        ),
        actions: [
          GlassIconButton(
            tooltip: state.activeFilterCount == 0
                ? 'Filtros de la extensión'
                : 'Filtros (${state.activeFilterCount})',
            onPressed: state.sourceId.isEmpty || offline ? null : _openFilters,
            icon: Icons.tune,
            color: state.activeFilterCount == 0
                ? null
                : Theme.of(context).colorScheme.primary,
          ),
          GlassIconButton(
            tooltip: 'Extensiones instaladas',
            onPressed: () => context.push('/extensions'),
            icon: Icons.extension_outlined,
          ),
          if (_isAdult)
            GlassIconButton(
              tooltip: 'Ocultar sección +18',
              onPressed: _hideAdultSection,
              icon: Icons.visibility_off_outlined,
            ),
          const SizedBox(width: 10),
        ],
      ),
      body: offline
          ? const _OfflineView()
          : Column(
              children: [
                if (_isAdult)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.visibility_outlined,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            state.isYaoiListing
                                ? 'Yaoi +18. Solo aparecen extensiones Yaoi/Boys '
                                      'Love, con todo su contenido.'
                                : 'Todo +18. Solo aparecen fuentes hentai, sin '
                                      'extensiones Yaoi.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_isAdult)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.explicit_outlined, size: 16),
                          label: const Text('Todo +18'),
                          selected: state.adultListing == AdultListing.hentai,
                          onSelected: (_) => ref
                              .read(_provider.notifier)
                              .setAdultListing(AdultListing.hentai),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          avatar: const Icon(Icons.favorite_outline, size: 16),
                          label: const Text('Yaoi +18'),
                          selected: state.adultListing == AdultListing.yaoi,
                          onSelected: (_) => ref
                              .read(_provider.notifier)
                              .setAdultListing(AdultListing.yaoi),
                        ),
                      ],
                    ),
                  ),
                if (_isAdult)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _openTagSearch,
                            icon: const Icon(Icons.tag, size: 18),
                            label: Text(
                              state.tagFilter == null
                                  ? 'Buscar por etiqueta'
                                  : 'Etiqueta: ${state.tagFilter}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (state.tagFilter != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Quitar etiqueta',
                            onPressed: () =>
                                ref.read(_provider.notifier).setTagFilter(null),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (state.availableTags.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lightbulb_outline,
                          size: 15,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isAdult ? 'Sugerencias +18' : 'Sugerencias',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: state.availableTags.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return ChoiceChip(
                              avatar: const Icon(Icons.sell_outlined, size: 16),
                              label: const Text('Todas'),
                              selected: state.tagFilter == null,
                              onSelected: (_) => ref
                                  .read(_provider.notifier)
                                  .setTagFilter(null),
                            );
                          }
                          final tag = state.availableTags[index - 1];
                          final selected = state.tagFilter == tag;
                          return ChoiceChip(
                            avatar: const Icon(Icons.tag, size: 16),
                            label: Text(tag),
                            selected: selected,
                            onSelected: (_) => ref
                                .read(_provider.notifier)
                                .setTagFilter(selected ? null : tag),
                          );
                        },
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: _onQueryChanged,
                    onSubmitted: (value) {
                      _debounce?.cancel();
                      ref.read(_provider.notifier).setTitle(value.trim());
                    },
                    decoration: InputDecoration(
                      hintText: state.isYaoiListing
                          ? 'Buscar yaoi en ${state.language.label.toLowerCase()}…'
                          : _isAdult
                          ? 'Buscar hentai en ${state.language.label.toLowerCase()}…'
                          : 'Buscar manga en ${state.language.label.toLowerCase()}…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Limpiar',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _searchController.clear();
                                ref.read(_provider.notifier).setTitle('');
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.translate, size: 16),
                        label: const Text('Español'),
                        selected: state.language == ExploreLanguage.spanish,
                        onSelected: (_) =>
                            _setLanguage(ExploreLanguage.spanish),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        avatar: const Icon(Icons.language, size: 16),
                        label: const Text('Inglés'),
                        selected: state.language == ExploreLanguage.english,
                        onSelected: (_) =>
                            _setLanguage(ExploreLanguage.english),
                      ),
                    ],
                  ),
                ),
                if (sources.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: sources.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final source = sources[index];
                          return ChoiceChip(
                            avatar: const Icon(Icons.extension, size: 16),
                            label: Text(
                              '${source.name} · ${source.languageLabel}',
                            ),
                            selected: state.sourceId == source.sourceId,
                            onSelected: (_) => ref
                                .read(_provider.notifier)
                                .setSource(source.sourceId),
                          );
                        },
                      ),
                    ),
                  ),
                if (!_isAdult)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: MangaType.values.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final type = index == 0
                              ? null
                              : MangaType.values[index - 1];
                          final selected = state.typeFilter == type;
                          return ChoiceChip(
                            avatar: Icon(
                              type == null
                                  ? Icons.apps
                                  : Icons.category_outlined,
                              size: 16,
                            ),
                            label: Text(type?.label ?? 'Todo'),
                            selected: selected,
                            onSelected: (_) => ref
                                .read(_provider.notifier)
                                .setTypeFilter(
                                  selected && type != null ? null : type,
                                ),
                          );
                        },
                      ),
                    ),
                  ),
                if (state.error != null && state.items.isNotEmpty)
                  AppErrorView(
                    error: state.error,
                    compact: true,
                    onRetry: () => ref.read(_provider.notifier).loadMore(),
                  ),
                Expanded(
                  child: _buildResults(
                    state,
                    extensionsValue,
                    sources,
                    favoriteKeys,
                  ),
                ),
              ],
            ),
    );
  }

  List<MihonSourceInfo> _sourcesFor(
    List<MihonExtension> extensions,
    ExploreLanguage language,
    AdultListing adultListing,
  ) {
    final seen = <String>{};
    final result = <MihonSourceInfo>[];
    for (final extension in extensions) {
      for (final source in extension.sources) {
        if (!_isSourceAllowed(
          extension,
          source,
          adult: _isAdult,
          listing: adultListing,
        )) {
          continue;
        }
        final matches = language == ExploreLanguage.spanish
            ? isSpanishMihonSource(source)
            : isEnglishMihonSource(source);
        if (!matches) continue;
        if (seen.add(source.sourceId)) result.add(source);
      }
    }
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  bool _isSourceAllowed(
    MihonExtension extension,
    MihonSourceInfo source, {
    required bool adult,
    required AdultListing listing,
  }) {
    // En general se excluyen las fuentes inequívocamente adultas.
    if (!adult) return !isAdultOnlyMihonSource(extension, source);
    // Yaoi +18 sólo acepta extensiones Yaoi/Boys Love.
    if (listing == AdultListing.yaoi) {
      return isYaoiMihonSource(extension, source);
    }
    // Todo +18 solo acepta fuentes hentai, excluyendo las de Yaoi.
    return isHentaiMihonSource(extension, source) &&
        !isYaoiMihonSource(extension, source);
  }

  void _scheduleInitialSelection(
    List<MihonSourceInfo> sources,
    List<MihonExtension> extensions,
  ) {
    if (_initialSelectionApplied) {
      _ensureSource(sources);
      return;
    }
    if (_initialSelectionScheduled) return;

    final requestedSource = widget.initialSource ?? '';
    final listing = ref.read(_provider).adultListing;
    final validSource =
        requestedSource.isNotEmpty &&
        extensions.any(
          (extension) => extension.sources.any(
            (source) =>
                source.sourceId == requestedSource &&
                _isSourceAllowed(
                  extension,
                  source,
                  adult: _isAdult,
                  listing: listing,
                ),
          ),
        );
    final requestedLanguage = exploreLanguageFromCode(widget.initialLanguage);
    var language = requestedLanguage;
    if (language == null && validSource) {
      for (final extension in extensions) {
        for (final source in extension.sources) {
          if (source.sourceId != requestedSource) continue;
          language =
              isEnglishMihonSource(source) && !isSpanishMihonSource(source)
              ? ExploreLanguage.english
              : ExploreLanguage.spanish;
        }
      }
    }

    if (!validSource && language == null) {
      _initialSelectionApplied = true;
      _ensureSource(sources);
      return;
    }

    _initialSelectionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialSelectionScheduled = false;
      _initialSelectionApplied = true;
      if (!mounted) return;
      ref
          .read(_provider.notifier)
          .applySelection(
            language: language,
            sourceId: validSource ? requestedSource : null,
          );
    });
  }

  void _ensureSource(List<MihonSourceInfo> sources) {
    if (sources.isEmpty) return;
    final current = ref.read(_provider);
    if (sources.any((source) => source.sourceId == current.sourceId)) return;

    final target = sources.first.sourceId;
    if (_pendingSource == target) return;
    _pendingSource = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingSource = null;
      if (!mounted) return;
      final state = ref.read(_provider);
      if (sources.any((source) => source.sourceId == state.sourceId)) return;
      ref.read(_provider.notifier).setSource(target);
    });
  }

  void _setLanguage(ExploreLanguage language) {
    ref.read(_provider.notifier).setLanguage(language);
  }

  Widget _buildResults(
    ExploreState state,
    AsyncValue<List<MihonExtension>> extensionsValue,
    List<MihonSourceInfo> sources,
    Set<String> favoriteKeys,
  ) {
    if (extensionsValue.isLoading) {
      return const AppLoadingView(message: 'Leyendo extensiones…');
    }
    if (extensionsValue.hasError) {
      return AppErrorView(
        error: extensionsValue.error!,
        onRetry: () => ref.invalidate(mihonExtensionsProvider),
      );
    }

    final extensions = extensionsValue.valueOrNull ?? const <MihonExtension>[];
    if (extensions.isEmpty) {
      return AppEmptyView(
        icon: Icons.extension_outlined,
        title: 'Sin extensiones instaladas',
        message:
            'Descarga un APK de extensión en tu dispositivo y ábrelo desde '
            '"Instalar desde Descargas".',
        action: FilledButton.icon(
          onPressed: () => context.push('/extensions'),
          icon: const Icon(Icons.extension),
          label: const Text('Gestionar extensiones'),
        ),
      );
    }

    if (sources.isEmpty) {
      final listing = state.adultListing;
      final hasSources =
          _isAdult &&
          extensions.any(
            (extension) => extension.sources.any(
              (source) => _isSourceAllowed(
                extension,
                source,
                adult: true,
                listing: listing,
              ),
            ),
          );
      if (_isAdult && !hasSources) {
        final isYaoi = listing == AdultListing.yaoi;
        return AppEmptyView(
          icon: Icons.visibility_off_outlined,
          title: isYaoi ? 'Sin fuentes Yaoi' : 'Sin fuentes hentai',
          message: isYaoi
              ? 'Instala o activa una extensión Yaoi/Boys Love para ver este '
                    'contenido.'
              : 'Instala o activa una extensión hentai (sin Yaoi) para ver '
                    'contenido en esta sección.',
          action: FilledButton.icon(
            onPressed: () => context.push('/extensions'),
            icon: const Icon(Icons.extension),
            label: const Text('Gestionar extensiones'),
          ),
        );
      }
      final next = state.language == ExploreLanguage.spanish
          ? ExploreLanguage.english
          : ExploreLanguage.spanish;
      final adultTitle = state.adultListing == AdultListing.yaoi
          ? 'Sin fuentes Yaoi en ${state.language.label.toLowerCase()}'
          : 'Sin fuentes hentai en ${state.language.label.toLowerCase()}';
      return AppEmptyView(
        icon: Icons.translate,
        title: _isAdult
            ? adultTitle
            : 'Sin fuentes en ${state.language.label.toLowerCase()}',
        message:
            'Instala una extensión para este idioma o cambia a la otra '
            'pestaña.',
        action: FilledButton.tonal(
          onPressed: () => _setLanguage(next),
          child: Text('Ver en ${next.label.toLowerCase()}'),
        ),
      );
    }

    if (state.sourceId.isEmpty) {
      return const AppLoadingView(message: 'Preparando fuente…');
    }

    if (state.isLoading && state.items.isEmpty) {
      return const AppLoadingView(message: 'Buscando manga…');
    }
    if (state.error != null && state.items.isEmpty) {
      return AppErrorView(
        error: state.error,
        onRetry: () => ref.read(_provider.notifier).refresh(),
      );
    }
    if (state.items.isEmpty) {
      final type = state.typeFilter;
      final tag = state.tagFilter;
      if (tag != null) {
        return AppEmptyView(
          icon: Icons.tag,
          title: 'Sin resultados para "$tag"',
          message:
              'Prueba con otra etiqueta o carga más resultados de la '
              'extensión.',
          action: FilledButton.tonalIcon(
            onPressed: state.hasMore
                ? () => ref.read(_provider.notifier).loadMore()
                : () => ref.read(_provider.notifier).setTagFilter(null),
            icon: Icon(state.hasMore ? Icons.expand_more : Icons.close),
            label: Text(state.hasMore ? 'Buscar más' : 'Quitar etiqueta'),
          ),
        );
      }
      return AppEmptyView(
        icon: Icons.search_off,
        title: type == null ? 'Sin resultados' : 'Sin ${type.label} todavía',
        message: type != null
            ? 'No hay títulos clasificados como ${type.label} en esta página. '
                  'Vuelve a Todo y mantén pulsado un manga para clasificarlo.'
            : state.isYaoiListing
            ? 'La extensión Yaoi no devolvió resultados. Prueba con otro '
                  'título o fuente.'
            : _isAdult
            ? 'La extensión no devolvió resultados. Prueba con otro título '
                  'o fuente.'
            : 'Prueba con otro título o cambia de fuente.',
        action: type != null && state.hasMore
            ? FilledButton.tonalIcon(
                onPressed: () => ref.read(_provider.notifier).loadMore(),
                icon: const Icon(Icons.expand_more),
                label: const Text('Buscar más'),
              )
            : null,
      );
    }

    final showLoader = state.isLoadingMore;
    return RefreshIndicator(
      onRefresh: () => ref.read(_provider.notifier).refresh(),
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 140,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.5,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                if (index >= state.items.length) {
                  return const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                final manga = state.items[index];
                return MangaGridCard(
                  manga: manga,
                  isFavorite: favoriteKeys.contains(manga.identityKey),
                  onTap: () =>
                      context.push('/manga/${Uri.encodeComponent(manga.id)}'),
                  onLongPress: () => _classifyManga(manga),
                );
              }, childCount: state.items.length + (showLoader ? 1 : 0)),
            ),
          ),
        ],
      ),
    );
  }
}

class _TagSearchSheet extends ConsumerStatefulWidget {
  const _TagSearchSheet({required this.provider});

  static const String allTag = '__all__';

  final StateNotifierProvider<ExploreController, ExploreState> provider;

  @override
  ConsumerState<_TagSearchSheet> createState() => _TagSearchSheetState();
}

class _TagSearchSheetState extends ConsumerState<_TagSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(widget.provider.notifier).ensureTagsLoaded();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(widget.provider);
    final normalized = _query.trim().toLowerCase();
    final tags = normalized.isEmpty
        ? state.availableTags
        : state.availableTags
              .where((tag) => tag.toLowerCase().contains(normalized))
              .toList(growable: false);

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
                      child: Text(
                        'Buscar por etiqueta',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _controller,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Escribe una etiqueta…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar',
                            onPressed: () {
                              _controller.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                ),
              ),
              if (state.tagsLoading)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Cargando etiquetas de los mangas…',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: tags.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            state.tagsLoading
                                ? 'Cargando etiquetas…'
                                : 'No hay etiquetas disponibles. Carga más '
                                      'resultados o cambia de fuente.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          ListTile(
                            leading: const Icon(Icons.sell_outlined),
                            title: const Text('Todas las etiquetas'),
                            selected: state.tagFilter == null,
                            trailing: state.tagFilter == null
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () =>
                                Navigator.of(context)
                                    .pop(_TagSearchSheet.allTag),
                          ),
                          for (final tag in tags)
                            ListTile(
                              leading: const Icon(Icons.tag, size: 18),
                              title: Text(tag),
                              selected: state.tagFilter == tag,
                              trailing: state.tagFilter == tag
                                  ? const Icon(Icons.check)
                                  : null,
                              onTap: () => Navigator.of(context).pop(tag),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/chapter_order.dart';
import '../../core/utils/source_ids.dart';
import '../../data/models/chapter.dart';
import '../../data/models/manga.dart';
import '../../data/models/manga_page.dart';
import '../../data/models/user_settings.dart';
import '../../domain/models/chapter_query.dart';
import '../providers/app_providers.dart';
import '../providers/detail_providers.dart';
import '../providers/reader_providers.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.mangaId,
    required this.chapterId,
    this.language,
  });

  final String mangaId;
  final String chapterId;
  final String? language;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late ReadingMode _mode;
  late String _language;
  bool _showUi = true;

  /// Índice de la página activa dentro de la cadena continua de capítulos.
  int _globalPage = 0;
  int _initialPage = 0;
  bool _initialPositionApplied = false;
  bool _finishScheduled = false;

  /// Capítulos cargados en la sesión de lectura (orden de lectura).
  final List<Chapter> _chain = [];
  List<Chapter> _allChapters = const [];
  List<_ReaderSection> _sections = const [];
  List<_PageRef> _flat = const [];

  final Set<String> _readMarked = {};
  final Map<String, int> _lastSavedPage = {};
  final Map<String, int> _saveSeq = {};
  String? _pendingAppendId;
  String? _pendingPrependId;

  Manga? _manga;
  Chapter? _chapter;
  bool _suppressScroll = false;
  double _scrollProgress = 0;
  PageController? _pageController;
  final ScrollController _scrollController = ScrollController();
  final Set<String> _precached = {};

  @override
  void initState() {
    super.initState();
    _mode =
        ref.read(libraryProvider).readingModeFor(widget.mangaId) ??
        ref.read(settingsProvider).readingMode;
    _language = (widget.language?.isNotEmpty ?? false)
        ? widget.language!
        : ref.read(settingsProvider).chapterLanguage;
    final saved = ref
        .read(libraryProvider)
        .progressFor(widget.mangaId, widget.chapterId);
    _initialPage = saved?.page ?? 0;
    _globalPage = _initialPage;
    if (_mode == ReadingMode.horizontal) {
      _pageController = PageController(initialPage: _initialPage);
    }
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _saveInitialProgress();
    });
  }

  @override
  void dispose() {
    _pageController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<Manga> _resolveManga() async {
    final cached = _manga;
    if (cached != null) return cached;
    final manga = await ref.read(mangaProvider(widget.mangaId).future);
    _manga = manga;
    return manga;
  }

  Chapter? _resolvedChapter(String chapterId) {
    for (final chapter in _allChapters) {
      if (chapter.id == chapterId) return chapter;
    }
    if (chapterId == widget.chapterId) return _fallbackChapter();
    return null;
  }

  Future<Chapter?> _fetchChapter(String chapterId) async {
    try {
      final chapters = await ref.read(
        chaptersProvider(
          ChapterQuery(mangaId: widget.mangaId, language: _language),
        ).future,
      );
      for (final chapter in chapters) {
        if (chapter.id == chapterId) {
          if (chapterId == widget.chapterId) _chapter = chapter;
          return chapter;
        }
      }
    } catch (_) {}
    if (chapterId == widget.chapterId) return _fallbackChapter();
    return null;
  }

  /// Guarda el progreso de un capítulo. Las peticiones obsoletas se descartan
  /// para que una página antigua no sobrescriba la posición actual.
  Future<void> _saveProgress(String chapterId, int page) async {
    if (_lastSavedPage[chapterId] == page) return;
    final sequence = (_saveSeq[chapterId] ?? 0) + 1;
    _saveSeq[chapterId] = sequence;
    try {
      final manga = await _resolveManga();
      final chapter =
          _resolvedChapter(chapterId) ?? await _fetchChapter(chapterId);
      if (chapter == null || chapter.isExternal) return;
      if (_saveSeq[chapterId] != sequence) return;
      _lastSavedPage[chapterId] = page;
      await ref
          .read(libraryProvider.notifier)
          .saveProgress(manga, chapter, page: page);
    } catch (_) {
      // El progreso es best-effort: no bloquea la lectura.
    }
  }

  void _saveInitialProgress() {
    _saveProgress(widget.chapterId, _initialPage);
  }

  /// Si la lista de capítulos no está disponible, las fuentes que conocemos
  /// pueden registrar igualmente el progreso con los datos de la ruta.
  Chapter? _fallbackChapter() {
    if (!isMihonId(widget.mangaId) && !isAtsumaruId(widget.mangaId)) {
      return null;
    }
    return Chapter(
      id: widget.chapterId,
      mangaId: widget.mangaId,
      translatedLanguage: _language,
    );
  }

  _PageRef? _pageAt(int index) {
    if (index < 0 || index >= _flat.length) return null;
    return _flat[index];
  }

  void _saveAt(int index) {
    final ref = _pageAt(index);
    if (ref == null) return;
    _saveProgress(ref.chapter.id, ref.local);
  }

  void _markChapterRead(Chapter chapter) {
    if (!_readMarked.add(chapter.id)) return;
    ref
        .read(libraryProvider.notifier)
        .markChapterRead(widget.mangaId, chapter.id);
  }

  void _onScroll() {
    if (_suppressScroll) return;
    if (!_scrollController.hasClients || _flat.isEmpty) return;
    final max = _scrollController.position.maxScrollExtent;
    final progress = max <= 0
        ? 0.0
        : (_scrollController.offset / max).clamp(0.0, 1.0).toDouble();
    final index = _flat.length <= 1
        ? 0
        : (progress * (_flat.length - 1)).round();
    if (index != _globalPage) {
      _onGlobalPageChanged(index);
    } else if ((progress - _scrollProgress).abs() > 0.02) {
      setState(() => _scrollProgress = progress);
    }
  }

  void _onGlobalPageChanged(int index) {
    if (_flat.isEmpty) return;
    final target = index.clamp(0, _flat.length - 1);
    if (target == _globalPage) return;
    final previous = _pageAt(_globalPage);
    final current = _pageAt(target);
    setState(() => _globalPage = target);
    if (current == null) return;
    _markChapterRead(current.chapter);
    _saveAt(target);
    _precacheAt(target);
    if (previous?.chapter.id != current.chapter.id) {
      _finishScheduled = false;
    }
    _maybeFinish();
  }

  /// Al llegar a la última página del último capítulo, marca el manga como
  /// visto. Si el usuario retrocede antes del tiempo de espera, se cancela.
  void _maybeFinish() {
    if (_finishScheduled || _flat.isEmpty) return;
    if (_globalPage < _flat.length - 1) return;
    final active = _pageAt(_globalPage);
    if (active == null) return;
    if (_allChapters.isEmpty || _allChapters.last.id != active.chapter.id) {
      return;
    }
    _finishScheduled = true;
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      if (_globalPage < _flat.length - 1) {
        _finishScheduled = false;
        return;
      }
      _finishManga();
    });
  }

  Future<void> _finishManga() async {
    final active = _pageAt(_globalPage);
    if (active != null) {
      await _saveProgress(active.chapter.id, active.local);
    }
    if (!mounted) return;
    final ongoing = _manga?.status == 'ongoing';
    if (ongoing) {
      await ref
          .read(libraryProvider.notifier)
          .markMangaCaughtUp(widget.mangaId);
    } else {
      await ref
          .read(libraryProvider.notifier)
          .markMangaAsViewed(widget.mangaId);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ongoing
              ? 'Estás al día. Se ocultará hasta que salga un capítulo nuevo.'
              : 'Manga completado y movido a Vistos.',
        ),
      ),
    );
  }

  void _appendSection(Chapter chapter) {
    if (_chain.any((item) => item.id == chapter.id)) return;
    if (!mounted) return;
    setState(() => _chain.add(chapter));
  }

  void _prependSection(Chapter chapter) {
    if (_chain.any((item) => item.id == chapter.id)) return;
    final added =
        ref.read(chapterPagesProvider(chapter.id)).valueOrNull?.length ?? 0;
    if (added <= 0) return;
    final vertical = _mode == ReadingMode.vertical;
    final oldMax = vertical && _scrollController.hasClients
        ? _scrollController.position.maxScrollExtent
        : null;
    final oldOffset = vertical && _scrollController.hasClients
        ? _scrollController.offset
        : null;
    setState(() {
      _chain.insert(0, chapter);
      _globalPage += added;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!vertical) {
        final controller = _pageController;
        if (controller != null && controller.hasClients) {
          controller.jumpToPage(_globalPage);
        }
      } else if (oldMax != null &&
          oldOffset != null &&
          _scrollController.hasClients) {
        final newMax = _scrollController.position.maxScrollExtent;
        final delta = newMax - oldMax;
        _suppressScroll = true;
        _scrollController.jumpTo((oldOffset + delta).clamp(0.0, newMax));
        _suppressScroll = false;
        if (newMax > 0) {
          _scrollProgress = _scrollController.offset / newMax;
        }
      }
    });
  }

  int _sectionStart(int sectionIndex) {
    var start = 0;
    for (var i = 0; i < sectionIndex && i < _sections.length; i++) {
      start += _sections[i].pages.length;
    }
    return start;
  }

  void _toggleUi() {
    setState(() => _showUi = !_showUi);
  }

  void _handleTap(TapUpDetails details) {
    final size = MediaQuery.sizeOf(context);
    final dx = details.globalPosition.dx;
    final dy = details.globalPosition.dy;
    final inCenter =
        dx > size.width * 0.25 &&
        dx < size.width * 0.75 &&
        dy > size.height * 0.2 &&
        dy < size.height * 0.8;
    if (inCenter) _toggleUi();
  }

  void _toggleMode() {
    final previousController = _pageController;
    final nextMode = _mode == ReadingMode.vertical
        ? ReadingMode.horizontal
        : ReadingMode.vertical;

    setState(() {
      _mode = nextMode;
      _scrollProgress = 0;
      _pageController = nextMode == ReadingMode.horizontal
          ? PageController(initialPage: _globalPage)
          : null;
    });
    ref
        .read(libraryProvider.notifier)
        .setReadingModeForManga(widget.mangaId, nextMode);

    // El PageView anterior sigue usando el controlador durante este frame.
    if (previousController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previousController.dispose();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyGlobalPosition();
      _precacheAt(_globalPage);
    });
  }

  void _applyGlobalPosition() {
    if (_flat.isEmpty) return;
    final target = _globalPage.clamp(0, _flat.length - 1);
    if (_mode == ReadingMode.vertical) {
      if (!_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      if (max <= 0) return;
      final fraction = _flat.length <= 1
          ? 0.0
          : (target / (_flat.length - 1)).clamp(0.0, 1.0);
      _suppressScroll = true;
      _scrollController.jumpTo(max * fraction);
      _suppressScroll = false;
    } else {
      final controller = _pageController;
      if (controller != null && controller.hasClients) {
        controller.jumpToPage(target);
      }
    }
  }

  Map<String, String> _headersFor(MangaPage page) => {
    'User-Agent': AppConstants.userAgent,
    ...page.headers,
  };

  File? _localFileFor(MangaPage page) {
    final uri = Uri.tryParse(page.url);
    if (uri == null || uri.scheme != 'file') return null;
    return File.fromUri(uri);
  }

  ImageProvider _providerFor(MangaPage page) {
    final localFile = _localFileFor(page);
    if (localFile != null) return FileImage(localFile);
    return CachedNetworkImageProvider(page.url, headers: _headersFor(page));
  }

  Widget _buildPageImage(MangaPage page, {required BoxFit fit}) {
    final localFile = _localFileFor(page);
    if (localFile != null) {
      return Image.file(
        localFile,
        width: double.infinity,
        fit: fit,
        errorBuilder: (_, _, _) => const _PageError(),
      );
    }
    return CachedNetworkImage(
      imageUrl: page.url,
      httpHeaders: _headersFor(page),
      width: double.infinity,
      fit: fit,
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, _) => const _PagePlaceholder(),
      errorWidget: (_, _, _) => const _PageError(),
    );
  }

  void _precacheAt(int index) {
    for (var i = index - 1; i <= index + 2; i++) {
      if (i < 0 || i >= _flat.length) continue;
      final page = _flat[i].page;
      if (_precached.contains(page.url)) continue;
      _precached.add(page.url);
      precacheImage(_providerFor(page), context).catchError((_) {});
    }
  }

  Future<void> _openChapter(Chapter chapter) async {
    if (!mounted) return;
    // Esperar a que el progreso actual quede guardado antes de reemplazar la
    // pantalla; de lo contrario el `ref` de esta página ya estaría destruido.
    final active = _pageAt(_globalPage);
    if (active != null) {
      await _saveProgress(active.chapter.id, active.local);
    }
    if (!mounted) return;
    context.pushReplacement(
      '/manga/${Uri.encodeComponent(widget.mangaId)}/read/'
      '${Uri.encodeComponent(chapter.id)}'
      '?lang=${Uri.encodeComponent(chapter.translatedLanguage)}',
    );
  }

  /// Salta al inicio de un capítulo que ya forma parte de la cadena continua.
  /// Si aún no está cargado, abre el capítulo en una ruta nueva.
  void _jumpToChapter(Chapter chapter) {
    final index = _sections.indexWhere(
      (section) => section.chapter.id == chapter.id,
    );
    if (index < 0) {
      _openChapter(chapter);
      return;
    }
    final target = _sectionStart(index);
    if (target >= _flat.length) {
      _openChapter(chapter);
      return;
    }
    _finishScheduled = false;
    setState(() => _globalPage = target);
    _markChapterRead(chapter);
    _saveAt(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyGlobalPosition();
      _precacheAt(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final mangaValue = ref.watch(mangaProvider(widget.mangaId));
    final settings = ref.watch(settingsProvider);

    return mangaValue.when(
      loading: () => const Scaffold(
        backgroundColor: Colors.black,
        body: AppLoadingView(message: 'Comprobando contenido…'),
      ),
      error: (error, _) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: AppErrorView(
          error: error,
          onRetry: () => ref.invalidate(mangaProvider(widget.mangaId)),
        ),
      ),
      data: (manga) {
        final adultBlocked =
            manga.isAdultContent &&
            (!settings.ageConfirmed || !settings.adultSectionUnlocked);
        if (!settings.allowsContentRating(manga.contentRating) ||
            adultBlocked) {
          return _buildRestricted();
        }
        _manga = manga;
        return _buildReader();
      },
    );
  }

  Widget _buildRestricted() {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Contenido restringido'),
      ),
      body: AppEmptyView(
        icon: Icons.lock_outline,
        title: 'Contenido no disponible',
        message:
            'Este manga no está disponible con tus filtros de contenido '
            'actuales. Puedes cambiarlos en Ajustes.',
        action: FilledButton.tonalIcon(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Volver'),
        ),
      ),
    );
  }

  Widget _buildReader() {
    final chaptersValue = ref.watch(
      chaptersProvider(
        ChapterQuery(mangaId: widget.mangaId, language: _language),
      ),
    );

    // Las extensiones no garantizan el orden de los capítulos. Se ordenan por
    // número para que "siguiente" y "anterior" apunten al capítulo correcto.
    final chapters = sortChapters(
      chaptersValue.valueOrNull ?? const <Chapter>[],
    );
    Chapter? currentChapter;
    for (final chapter in chapters) {
      if (chapter.id == widget.chapterId) {
        currentChapter = chapter;
        break;
      }
    }

    // Los capítulos oficiales enlazados (por ejemplo MangaPlus) no viven en
    // MangaDex@Home: se abren en el navegador en lugar de mostrar un lector vacío.
    if (currentChapter != null && currentChapter.isExternal) {
      return _buildExternalChapter(currentChapter);
    }

    _allChapters = chapters;
    if (currentChapter != null) _chapter = currentChapter;

    final routeChapter =
        currentChapter ??
        _chapter ??
        _fallbackChapter() ??
        Chapter(
          id: widget.chapterId,
          mangaId: widget.mangaId,
          translatedLanguage: _language,
        );
    if (_chain.isEmpty) {
      _chain.add(routeChapter);
    } else {
      final routeIndex = _chain.indexWhere(
        (chapter) => chapter.id == routeChapter.id,
      );
      if (routeIndex >= 0) {
        _chain[routeIndex] = routeChapter;
      } else if (currentChapter != null) {
        _chain
          ..clear()
          ..add(routeChapter);
        _globalPage = _initialPage;
      }
    }
    for (var i = 0; i < _chain.length; i++) {
      final resolved = _resolvedChapter(_chain[i].id);
      if (resolved != null) _chain[i] = resolved;
    }

    final sections = <_ReaderSection>[];
    for (final chapter in _chain) {
      final value = ref.watch(chapterPagesProvider(chapter.id));
      final pages = value.valueOrNull ?? const <MangaPage>[];
      if (pages.isEmpty) continue;
      sections.add(_ReaderSection(chapter: chapter, pages: pages));
    }
    final flat = <_PageRef>[];
    for (var s = 0; s < sections.length; s++) {
      final section = sections[s];
      for (var p = 0; p < section.pages.length; p++) {
        flat.add(
          _PageRef(
            section: s,
            chapter: section.chapter,
            local: p,
            page: section.pages[p],
          ),
        );
      }
    }
    _sections = sections;
    _flat = flat;
    if (flat.isNotEmpty && _globalPage >= flat.length) {
      _globalPage = flat.length - 1;
    }

    final routePagesValue = ref.watch(chapterPagesProvider(widget.chapterId));
    final active = _pageAt(_globalPage);

    if (flat.isNotEmpty && !_initialPositionApplied) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _initialPositionApplied = true;
        _applyGlobalPosition();
        _precacheAt(_globalPage);
        final current = _pageAt(_globalPage);
        if (current != null) _markChapterRead(current.chapter);
        if (mounted) setState(() {});
      });
    }

    if (flat.isNotEmpty &&
        active != null &&
        !_readMarked.contains(active.chapter.id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = _pageAt(_globalPage);
        if (current != null) _markChapterRead(current.chapter);
      });
    }

    final autoNext = ref.watch(settingsProvider).autoNextChapter;
    if (flat.isNotEmpty && _initialPositionApplied) {
      // Prefetch y anexado del capítulo siguiente al acercarse al final.
      if (autoNext && _sections.isNotEmpty && _globalPage >= flat.length - 3) {
        final lastChapter = _sections.last.chapter;
        final lastIndex = chapters.indexWhere((c) => c.id == lastChapter.id);
        if (lastIndex >= 0 && lastIndex + 1 < chapters.length) {
          final nextChapter = chapters[lastIndex + 1];
          if (!nextChapter.isExternal) {
            final nextValue = ref.watch(chapterPagesProvider(nextChapter.id));
            final nextPages = nextValue.valueOrNull;
            if (nextPages != null &&
                nextPages.isNotEmpty &&
                _pendingAppendId != nextChapter.id) {
              _pendingAppendId = nextChapter.id;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _pendingAppendId = null;
                if (!mounted) return;
                _appendSection(nextChapter);
              });
            }
          }
        }
      }
      // Prefetch y anteposición del capítulo anterior al acercarse al inicio.
      if (_sections.isNotEmpty && _globalPage <= 2) {
        final firstChapter = _sections.first.chapter;
        final firstIndex = chapters.indexWhere((c) => c.id == firstChapter.id);
        if (firstIndex > 0) {
          final previousChapter = chapters[firstIndex - 1];
          if (!previousChapter.isExternal) {
            final previousValue = ref.watch(
              chapterPagesProvider(previousChapter.id),
            );
            final previousPages = previousValue.valueOrNull;
            if (previousPages != null &&
                previousPages.isNotEmpty &&
                _pendingPrependId != previousChapter.id) {
              _pendingPrependId = previousChapter.id;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _pendingPrependId = null;
                if (!mounted) return;
                _prependSection(previousChapter);
              });
            }
          }
        }
      }
    }

    if (flat.isNotEmpty && _globalPage >= flat.length - 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _maybeFinish();
      });
    }

    final activeChapter = active?.chapter ?? currentChapter ?? routeChapter;
    final neighbors = chapterNeighbors(chapters, activeChapter);
    final activeTotal = active == null
        ? 0
        : _sections[active.section].pages.length;

    if (flat.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: routePagesValue.when(
          loading: () => const AppLoadingView(message: 'Cargando páginas…'),
          error: (error, _) => AppErrorView(
            error: error,
            onRetry: () =>
                ref.invalidate(chapterPagesProvider(widget.chapterId)),
          ),
          data: (_) => _buildEmptyChapter(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _buildPages()),
          _buildTopBar(activeChapter, activeTotal),
          _buildBottomBar(
            totalPages: activeTotal,
            previous: neighbors.previous,
            next: neighbors.next,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyChapter() {
    final isAtsumaru = isAtsumaruId(widget.mangaId);
    final isMihon = isMihonId(widget.mangaId);
    return AppEmptyView(
      icon: Icons.image_not_supported_outlined,
      title: 'Capítulo sin páginas',
      message: isAtsumaru
          ? 'Atsumaru no devolvió imágenes para este capítulo.'
          : isMihon
          ? 'La extensión no devolvió imágenes para este '
                'capítulo. Prueba a recargar o abre otro capítulo.'
          : 'Este capítulo no tiene imágenes disponibles.',
      action: null,
    );
  }

  Widget _buildExternalChapter(Chapter chapter) {
    final url = chapter.externalUrl;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          chapter.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: AppEmptyView(
        icon: Icons.open_in_new,
        title: 'Capítulo externo',
        message:
            'Este capítulo se lee en un sitio externo, como MangaPlus. '
            'Yomu no aloja ni muestra sus páginas.',
        action: url == null || url.isEmpty
            ? null
            : FilledButton.icon(
                onPressed: () => _launchLink(url),
                icon: const Icon(Icons.open_in_browser),
                label: const Text('Abrir capítulo'),
              ),
      ),
    );
  }

  Future<void> _launchLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir el enlace externo.')),
    );
  }

  Widget _buildPages() {
    if (_mode == ReadingMode.vertical) {
      return ListView.builder(
        controller: _scrollController,
        itemCount: _flat.length,
        itemBuilder: (context, index) {
          return _ZoomableImage(
            onTapUp: _handleTap,
            child: _buildPageImage(_flat[index].page, fit: BoxFit.fitWidth),
          );
        },
      );
    }

    return PageView.builder(
      controller: _pageController,
      reverse: true,
      itemCount: _flat.length,
      onPageChanged: _onGlobalPageChanged,
      itemBuilder: (context, index) {
        return _ZoomableImage(
          onTapUp: _handleTap,
          child: Center(
            child: _buildPageImage(_flat[index].page, fit: BoxFit.contain),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(Chapter? chapter, int totalPages) {
    final localPage = _pageAt(_globalPage)?.local ?? 0;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_showUi,
        child: AnimatedOpacity(
          opacity: _showUi ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: GlassSurface(
                borderRadius: const BorderRadius.all(Radius.circular(26)),
                blurSigma: 26,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Volver',
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.arrow_back),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            chapter?.displayTitle ?? 'Lector',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '${localPage + 1} / ${totalPages == 0 ? '—' : totalPages}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: _mode == ReadingMode.vertical
                          ? 'Modo horizontal'
                          : 'Modo vertical',
                      onPressed: _toggleMode,
                      icon: Icon(
                        _mode == ReadingMode.vertical
                            ? Icons.view_carousel_outlined
                            : Icons.view_agenda_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar({
    required int totalPages,
    required Chapter? previous,
    required Chapter? next,
  }) {
    final localPage = _pageAt(_globalPage)?.local ?? 0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !_showUi,
        child: AnimatedOpacity(
          opacity: _showUi ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: GlassSurface(
                borderRadius: const BorderRadius.all(Radius.circular(26)),
                blurSigma: 26,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Capítulo anterior',
                      onPressed: previous == null
                          ? null
                          : () => _jumpToChapter(previous),
                      icon: const Icon(Icons.skip_previous),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          totalPages == 0
                              ? 'Cargando…'
                              : 'Página ${localPage + 1} de $totalPages',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Capítulo siguiente',
                      onPressed: next == null
                          ? null
                          : () => _jumpToChapter(next),
                      icon: const Icon(Icons.skip_next),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({required this.onTapUp, required this.child});

  final GestureTapUpCallback onTapUp;
  final Widget child;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final TransformationController _controller = TransformationController();
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleTransformChange);
  }

  void _handleTransformChange() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _isZoomed) {
      setState(() => _isZoomed = zoomed);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTransformChange);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: widget.onTapUp,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 4,
        panEnabled: _isZoomed,
        scaleEnabled: true,
        child: widget.child,
      ),
    );
  }
}

class _PagePlaceholder extends StatelessWidget {
  const _PagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 260,
      alignment: Alignment.center,
      color: const Color(0xFF0A1A12),
      child: const CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

class _PageError extends StatelessWidget {
  const _PageError();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      alignment: Alignment.center,
      color: const Color(0xFF0A1A12),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Colors.white38),
          SizedBox(height: 8),
          Text(
            'No se pudo cargar la página',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Capítulo cargado dentro de la lectura continua.
class _ReaderSection {
  const _ReaderSection({required this.chapter, required this.pages});

  final Chapter chapter;
  final List<MangaPage> pages;
}

/// Referencia a una página de la cadena continua y a su capítulo.
class _PageRef {
  const _PageRef({
    required this.section,
    required this.chapter,
    required this.local,
    required this.page,
  });

  final int section;
  final Chapter chapter;
  final int local;
  final MangaPage page;
}

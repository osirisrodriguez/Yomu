import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Página de la lista vertical. [id] debe ser estable y único en la cadena.
class VerticalPage {
  const VerticalPage({required this.id, required this.image});

  final String id;
  final ImageProvider image;
}

/// Lista vertical continua que no se mueve sola.
///
/// La altura de una página se desconoce hasta que carga su imagen, por lo que
/// la extensión total del scroll es sólo una estimación y no sirve para saber
/// qué página se está leyendo. Esta lista:
///
/// * se construye alrededor de una página ancla: lo anterior crece hacia
///   arriba y lo posterior hacia abajo, así que añadir capítulos en cualquier
///   extremo no desplaza lo que se está leyendo;
/// * recuerda la proporción de cada imagen ya cargada, de modo que una página
///   reciclada vuelve con su altura exacta;
/// * compensa el desplazamiento cuando una página fuera de la vista cambia de
///   altura;
/// * informa de la página activa según su posición real en pantalla.
class VerticalPageList extends StatefulWidget {
  const VerticalPageList({
    super.key,
    required this.pages,
    required this.onPageChanged,
    required this.pageBuilder,
    required this.errorBuilder,
    required this.placeholder,
    this.initialIndex = 0,
  });

  final List<VerticalPage> pages;
  final int initialIndex;
  final ValueChanged<int> onPageChanged;

  /// Envuelve la imagen de cada página (zoom, gestos, etc.).
  final Widget Function(BuildContext context, Widget image) pageBuilder;
  final WidgetBuilder errorBuilder;
  final Widget placeholder;

  @override
  State<VerticalPageList> createState() => VerticalPageListState();
}

class VerticalPageListState extends State<VerticalPageList> {
  static const _centerKey = ValueKey('vertical-page-list-center');

  /// Alto/ancho supuesto mientras no se conoce ninguna imagen.
  static const double _defaultRatio = 1.4;

  /// Línea de lectura, como fracción de la altura visible.
  static const double _readingLine = 0.2;

  final ScrollController _controller = ScrollController(
    keepScrollOffset: false,
  );
  final GlobalKey _viewportKey = GlobalKey();
  final Map<String, double> _ratios = {};
  final Map<String, _PageItemState> _mounted = {};
  Map<String, int> _indexById = const {};
  double _lastRatio = _defaultRatio;
  double _pendingCorrection = 0;
  bool _suppress = false;
  late String _anchorId;

  @override
  void initState() {
    super.initState();
    _reindex();
    _anchorId = _idAt(widget.initialIndex);
    _controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(VerticalPageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reindex();
    if (!_indexById.containsKey(_anchorId)) {
      _anchorId = _idAt(widget.initialIndex);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _reindex() {
    _indexById = {
      for (var i = 0; i < widget.pages.length; i++) widget.pages[i].id: i,
    };
  }

  String _idAt(int index) => widget.pages.isEmpty
      ? ''
      : widget.pages[index.clamp(0, widget.pages.length - 1)].id;

  /// Coloca [index] al principio de la pantalla de forma exacta.
  void jumpToPage(int index) {
    if (widget.pages.isEmpty) return;
    setState(() {
      _anchorId = _idAt(index);
      _pendingCorrection = 0;
    });
    if (!_controller.hasClients) return;
    _suppress = true;
    _controller.jumpTo(0);
    _suppress = false;
  }

  double _ratioFor(String id) => _ratios.putIfAbsent(id, () => _lastRatio);

  RenderBox? get _viewportBox {
    final box = _viewportKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  /// Límites verticales de una página montada respecto a la vista.
  (double, double)? _boundsOf(String id, RenderBox viewport) {
    final box = _mounted[id]?.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    return (top, top + box.size.height);
  }

  void _onScroll() {
    if (_suppress) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reportCurrentPage();
      });
      return;
    }
    _reportCurrentPage();
  }

  void _reportCurrentPage() {
    final viewport = _viewportBox;
    if (viewport == null || widget.pages.isEmpty) return;
    final height = viewport.size.height;

    // La última página puede ser más corta que la pantalla y no llegar nunca
    // a la línea de lectura: cuenta como activa al verse entera.
    final last = widget.pages.length - 1;
    final lastBounds = _boundsOf(widget.pages[last].id, viewport);
    if (lastBounds != null && lastBounds.$2 <= height + 1) {
      widget.onPageChanged(last);
      return;
    }

    final line = height * _readingLine;
    for (final id in _mounted.keys) {
      final index = _indexById[id];
      final bounds = _boundsOf(id, viewport);
      if (index == null || bounds == null) continue;
      if (bounds.$1 <= line && bounds.$2 > line) {
        widget.onPageChanged(index);
        return;
      }
    }
  }

  void _onImageSize(String id, double ratio) {
    if (!mounted || !ratio.isFinite || ratio <= 0) return;
    final previous = _ratioFor(id);
    _lastRatio = ratio;
    if ((previous - ratio).abs() < 0.0001) return;

    final viewport = _viewportBox;
    final index = _indexById[id];
    final anchor = _indexById[_anchorId];
    if (viewport != null && index != null && anchor != null) {
      final bounds = _boundsOf(id, viewport);
      if (bounds != null) {
        final delta = (ratio - previous) * viewport.size.width;
        final line = viewport.size.height * _readingLine;
        if (index >= anchor) {
          // Crece hacia abajo: empujaría lo que se lee si quedó por encima.
          if (bounds.$2 <= line) _pendingCorrection += delta;
        } else if (bounds.$1 > line) {
          // Crece hacia arriba: empujaría lo que se lee si está por debajo.
          _pendingCorrection -= delta;
        }
      }
    }
    setState(() => _ratios[id] = ratio);
  }

  Widget _buildItem(int index) {
    final page = widget.pages[index];
    return _PageItem(
      key: ValueKey(page.id),
      page: page,
      ratio: _ratioFor(page.id),
      owner: this,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Se aplica aquí, después de las animaciones del frame y antes del layout,
    // para que la nueva altura y el nuevo desplazamiento se vean a la vez.
    if (_pendingCorrection != 0) {
      if (_controller.hasClients) {
        _controller.position.correctBy(_pendingCorrection);
      }
      _pendingCorrection = 0;
    }

    final anchor = _indexById[_anchorId] ?? 0;
    return CustomScrollView(
      key: _viewportKey,
      controller: _controller,
      center: _centerKey,
      slivers: [
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildItem(anchor - 1 - index),
            childCount: anchor,
          ),
        ),
        SliverList(
          key: _centerKey,
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildItem(anchor + index),
            childCount: widget.pages.length - anchor,
          ),
        ),
      ],
    );
  }
}

class _PageItem extends StatefulWidget {
  const _PageItem({
    super.key,
    required this.page,
    required this.ratio,
    required this.owner,
  });

  final VerticalPage page;
  final double ratio;
  final VerticalPageListState owner;

  @override
  State<_PageItem> createState() => _PageItemState();
}

class _PageItemState extends State<_PageItem> {
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    _onImage,
    onError: (_, _) {
      // El widget Image ya muestra el error.
    },
  );

  @override
  void initState() {
    super.initState();
    widget.owner._mounted[widget.page.id] = this;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_PageItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.image != widget.page.image) _resolve();
  }

  void _resolve() {
    final stream = widget.page.image.resolve(
      createLocalImageConfiguration(context),
    );
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool synchronous) {
    final ratio = info.image.height / info.image.width;
    info.dispose();
    if (!synchronous) {
      widget.owner._onImageSize(widget.page.id, ratio);
      return;
    }
    // La imagen ya estaba en memoria: no se puede reconstruir durante build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.owner._onImageSize(widget.page.id, ratio);
    });
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    if (identical(widget.owner._mounted[widget.page.id], this)) {
      widget.owner._mounted.remove(widget.page.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1 / widget.ratio,
      child: widget.owner.widget.pageBuilder(
        context,
        Image(
          image: widget.page.image,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          frameBuilder: (_, child, frame, synchronous) =>
              frame == null && !synchronous
              ? widget.owner.widget.placeholder
              : child,
          errorBuilder: (context, _, _) =>
              widget.owner.widget.errorBuilder(context),
        ),
      ),
    );
  }
}

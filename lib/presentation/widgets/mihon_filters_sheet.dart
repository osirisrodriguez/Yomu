import 'package:flutter/material.dart';

import '../../data/models/mihon_filter.dart';
import 'liquid_glass.dart';

Future<List<MihonFilter>?> showMihonFiltersSheet(
  BuildContext context, {
  required List<MihonFilter> filters,
  required String sourceName,
}) {
  return showModalBottomSheet<List<MihonFilter>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _MihonFiltersSheet(filters: filters, sourceName: sourceName),
  );
}

class _MihonFiltersSheet extends StatefulWidget {
  const _MihonFiltersSheet({required this.filters, required this.sourceName});

  final List<MihonFilter> filters;
  final String sourceName;

  @override
  State<_MihonFiltersSheet> createState() => _MihonFiltersSheetState();
}

class _MihonFiltersSheetState extends State<_MihonFiltersSheet> {
  late List<MihonFilter> _filters;
  final Map<String, TextEditingController> _textControllers = {};

  int get _activeCount =>
      _filters.fold(0, (total, filter) => total + filter.activeCount);

  @override
  void initState() {
    super.initState();
    _filters = widget.filters;
    _collectTextControllers(_filters);
  }

  @override
  void dispose() {
    for (final controller in _textControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _collectTextControllers(List<MihonFilter> filters) {
    for (final filter in filters) {
      if (filter.type == MihonFilterType.text) {
        _textControllers[filter.path] = TextEditingController(
          text: filter.text,
        );
      }
      _collectTextControllers(filter.children);
    }
  }

  void _syncTextControllers() {
    for (final filter in _flatten(_filters)) {
      if (filter.type != MihonFilterType.text) continue;
      final controller = _textControllers[filter.path];
      if (controller == null || controller.text == filter.text) continue;
      controller.value = TextEditingValue(
        text: filter.text,
        selection: TextSelection.collapsed(offset: filter.text.length),
      );
    }
  }

  Iterable<MihonFilter> _flatten(List<MihonFilter> filters) sync* {
    for (final filter in filters) {
      yield filter;
      yield* _flatten(filter.children);
    }
  }

  void _update(String path, MihonFilter Function(MihonFilter filter) update) {
    setState(() {
      _filters = updateMihonFilter(_filters, path, update);
    });
  }

  void _updateSilently(
    String path,
    MihonFilter Function(MihonFilter filter) update,
  ) {
    _filters = updateMihonFilter(_filters, path, update);
  }

  void _reset() {
    setState(() {
      _filters = _filters
          .map((filter) => filter.reset())
          .toList(growable: false);
      _syncTextControllers();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.45,
      maxChildSize: 0.98,
      builder: (context, scrollController) {
        return GlassSurface(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          blurSigma: 28,
          padding: EdgeInsets.zero,
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Filtros',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.sourceName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _activeCount == 0 ? null : _reset,
                      child: const Text('Limpiar'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: _buildFilters(_filters, depth: 0),
                ),
              ),
              const Divider(height: 1),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(_filters),
                      icon: const Icon(Icons.check),
                      label: Text(
                        _activeCount == 0
                            ? 'Aplicar filtros'
                            : 'Aplicar filtros ($_activeCount)',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildFilters(List<MihonFilter> filters, {required int depth}) {
    final widgets = <Widget>[];
    for (final filter in filters) {
      switch (filter.type) {
        case MihonFilterType.header:
          widgets.add(
            Padding(
              padding: EdgeInsets.fromLTRB(0, depth == 0 ? 12 : 16, 0, 6),
              child: Text(
                filter.name.toUpperCase(),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          );
        case MihonFilterType.separator:
          widgets.add(const Divider(height: 20));
        case MihonFilterType.group:
          if (filter.children.isEmpty) break;
          widgets.add(
            ExpansionTile(
              initiallyExpanded: depth == 0,
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              childrenPadding: const EdgeInsets.only(left: 12),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                filter.name,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              children: _buildFilters(filter.children, depth: depth + 1),
            ),
          );
        case MihonFilterType.select:
          if (filter.options.isEmpty) break;
          final value = filter.index.clamp(0, filter.options.length - 1);
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<int>(
                key: ValueKey('${filter.path}:select:$value'),
                initialValue: value,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: filter.name,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (var index = 0; index < filter.options.length; index++)
                    DropdownMenuItem(
                      value: index,
                      child: Text(
                        filter.options[index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (selected) {
                  if (selected == null) return;
                  _update(
                    filter.path,
                    (current) => current.copyWith(index: selected),
                  );
                },
              ),
            ),
          );
        case MihonFilterType.text:
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _textControllers[filter.path],
                decoration: InputDecoration(
                  labelText: filter.name,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) {
                  _updateSilently(
                    filter.path,
                    (current) => current.copyWith(text: value),
                  );
                },
              ),
            ),
          );
        case MihonFilterType.checkbox:
          widgets.add(
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(filter.name),
              value: filter.checked,
              onChanged: (value) {
                _update(
                  filter.path,
                  (current) => current.copyWith(checked: value),
                );
              },
            ),
          );
        case MihonFilterType.triState:
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(filter.name),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Ignorar'),
                        selected: filter.triState == 0,
                        onSelected: (_) => _update(
                          filter.path,
                          (current) => current.copyWith(triState: 0),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Incluir'),
                        selected: filter.triState == 1,
                        onSelected: (_) => _update(
                          filter.path,
                          (current) => current.copyWith(triState: 1),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Excluir'),
                        selected: filter.triState == 2,
                        onSelected: (_) => _update(
                          filter.path,
                          (current) => current.copyWith(triState: 2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        case MihonFilterType.sort:
          if (filter.options.isEmpty) break;
          final index = (filter.sortIndex ?? 0).clamp(
            0,
            filter.options.length - 1,
          );
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  DropdownButtonFormField<int>(
                    key: ValueKey('${filter.path}:sort:$index'),
                    initialValue: index,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: filter.name,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (
                        var option = 0;
                        option < filter.options.length;
                        option++
                      )
                        DropdownMenuItem(
                          value: option,
                          child: Text(
                            filter.options[option],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (selected) {
                      if (selected == null) return;
                      _update(
                        filter.path,
                        (current) => current.copyWith(sortIndex: selected),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Ascendente'),
                    value: filter.sortAscending,
                    onChanged: (value) {
                      _update(
                        filter.path,
                        (current) => current.copyWith(
                          sortIndex: current.sortIndex ?? 0,
                          sortAscending: value,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        case MihonFilterType.unknown:
          break;
      }
    }
    return widgets;
  }
}

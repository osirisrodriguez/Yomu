import '../../core/utils/json_utils.dart';

enum MihonFilterType {
  header,
  separator,
  group,
  select,
  text,
  checkbox,
  triState,
  sort,
  unknown,
}

MihonFilterType _filterType(String value) {
  switch (value.trim().toLowerCase()) {
    case 'header':
      return MihonFilterType.header;
    case 'separator':
      return MihonFilterType.separator;
    case 'group':
      return MihonFilterType.group;
    case 'select':
      return MihonFilterType.select;
    case 'text':
      return MihonFilterType.text;
    case 'checkbox':
      return MihonFilterType.checkbox;
    case 'tristate':
      return MihonFilterType.triState;
    case 'sort':
      return MihonFilterType.sort;
    default:
      return MihonFilterType.unknown;
  }
}

/// Filtro declarado por una extensión Mihon.
///
/// Guarda el valor actual y el valor por defecto para poder enviar sólo los
/// cambios al host y para reiniciar el formulario.
class MihonFilter {
  const MihonFilter({
    required this.path,
    required this.type,
    required this.name,
    this.options = const [],
    this.index = 0,
    this.defaultIndex = 0,
    this.text = '',
    this.defaultText = '',
    this.checked = false,
    this.defaultChecked = false,
    this.triState = 0,
    this.defaultTriState = 0,
    this.sortIndex,
    this.defaultSortIndex,
    this.sortAscending = true,
    this.defaultSortAscending = true,
    this.children = const [],
  });

  final String path;
  final MihonFilterType type;
  final String name;
  final List<String> options;

  final int index;
  final int defaultIndex;

  final String text;
  final String defaultText;

  final bool checked;
  final bool defaultChecked;

  final int triState;
  final int defaultTriState;

  final int? sortIndex;
  final int? defaultSortIndex;
  final bool sortAscending;
  final bool defaultSortAscending;

  final List<MihonFilter> children;

  bool get isInteractive =>
      type == MihonFilterType.select ||
      type == MihonFilterType.text ||
      type == MihonFilterType.checkbox ||
      type == MihonFilterType.triState ||
      type == MihonFilterType.sort;

  bool get isActive {
    switch (type) {
      case MihonFilterType.select:
        return index != defaultIndex;
      case MihonFilterType.text:
        return text.trim() != defaultText.trim();
      case MihonFilterType.checkbox:
        return checked != defaultChecked;
      case MihonFilterType.triState:
        return triState != defaultTriState;
      case MihonFilterType.sort:
        return sortIndex != defaultSortIndex ||
            sortAscending != defaultSortAscending;
      case MihonFilterType.group:
        return children.any((child) => child.isActive);
      case MihonFilterType.header:
      case MihonFilterType.separator:
      case MihonFilterType.unknown:
        return false;
    }
  }

  int get activeCount {
    final own = isInteractive && isActive ? 1 : 0;
    return children.fold(own, (total, child) => total + child.activeCount);
  }

  List<Map<String, dynamic>> get selections {
    final result = <Map<String, dynamic>>[];
    _collectSelections(result);
    return result;
  }

  void _collectSelections(List<Map<String, dynamic>> result) {
    if (isInteractive && isActive) {
      switch (type) {
        case MihonFilterType.select:
          result.add({'path': path, 'type': 'select', 'index': index});
        case MihonFilterType.text:
          result.add({'path': path, 'type': 'text', 'text': text});
        case MihonFilterType.checkbox:
          result.add({'path': path, 'type': 'checkbox', 'checked': checked});
        case MihonFilterType.triState:
          result.add({'path': path, 'type': 'tristate', 'triState': triState});
        case MihonFilterType.sort:
          if (sortIndex != null) {
            result.add({
              'path': path,
              'type': 'sort',
              'index': sortIndex,
              'ascending': sortAscending,
            });
          }
        case MihonFilterType.group:
        case MihonFilterType.header:
        case MihonFilterType.separator:
        case MihonFilterType.unknown:
          break;
      }
    }
    for (final child in children) {
      child._collectSelections(result);
    }
  }

  MihonFilter copyWith({
    int? index,
    String? text,
    bool? checked,
    int? triState,
    int? sortIndex,
    bool? sortAscending,
    List<MihonFilter>? children,
  }) {
    return MihonFilter(
      path: path,
      type: type,
      name: name,
      options: options,
      index: index ?? this.index,
      defaultIndex: defaultIndex,
      text: text ?? this.text,
      defaultText: defaultText,
      checked: checked ?? this.checked,
      defaultChecked: defaultChecked,
      triState: triState ?? this.triState,
      defaultTriState: defaultTriState,
      sortIndex: sortIndex ?? this.sortIndex,
      defaultSortIndex: defaultSortIndex,
      sortAscending: sortAscending ?? this.sortAscending,
      defaultSortAscending: defaultSortAscending,
      children: children ?? this.children,
    );
  }

  MihonFilter reset() {
    return MihonFilter(
      path: path,
      type: type,
      name: name,
      options: options,
      index: defaultIndex,
      defaultIndex: defaultIndex,
      text: defaultText,
      defaultText: defaultText,
      checked: defaultChecked,
      defaultChecked: defaultChecked,
      triState: defaultTriState,
      defaultTriState: defaultTriState,
      sortIndex: defaultSortIndex,
      defaultSortIndex: defaultSortIndex,
      sortAscending: defaultSortAscending,
      defaultSortAscending: defaultSortAscending,
      children: children.map((child) => child.reset()).toList(growable: false),
    );
  }

  factory MihonFilter.fromMap(Map<String, dynamic> json) {
    final type = _filterType(asString(json['type']));
    final index = asInt(json['index']) ?? 0;
    final text = asString(json['text']);
    final checked = json['checked'] == true;
    final triState = asInt(json['triState']) ?? 0;
    final sortIndex = asInt(json['index']);
    final sortAscending = json['ascending'] != false;
    return MihonFilter(
      path: asString(json['path']),
      type: type,
      name: asString(json['name'], 'Filtro'),
      options: asList(json['options'])
          .map((option) => option.toString())
          .toList(growable: false),
      index: index,
      defaultIndex: index,
      text: text,
      defaultText: text,
      checked: checked,
      defaultChecked: checked,
      triState: triState,
      defaultTriState: triState,
      sortIndex: sortIndex,
      defaultSortIndex: sortIndex,
      sortAscending: sortAscending,
      defaultSortAscending: sortAscending,
      children: asList(json['children'])
          .map((item) => MihonFilter.fromMap(asMap(item)))
          .toList(growable: false),
    );
  }
}

List<MihonFilter> mihonFiltersFromList(dynamic value) {
  return asList(value)
      .map((item) => MihonFilter.fromMap(asMap(item)))
      .toList(growable: false);
}

List<Map<String, dynamic>> mihonFilterSelections(List<MihonFilter> filters) {
  return [for (final filter in filters) ...filter.selections];
}

bool _isYaoiLabel(String value) {
  final normalized = value.toLowerCase().trim();
  return normalized.contains('yaoi') ||
      normalized.contains('boys love') ||
      normalized.contains("boy's love") ||
      normalized == 'bl';
}

/// Busca un filtro de gǸnero Yaoi declarado por la extensi��n.
MihonFilter? findMihonYaoiFilter(List<MihonFilter> filters) {
  for (final filter in filters) {
    switch (filter.type) {
      case MihonFilterType.select:
        if (filter.options.any(_isYaoiLabel)) return filter;
      case MihonFilterType.checkbox:
        if (_isYaoiLabel(filter.name)) return filter;
      case MihonFilterType.triState:
        if (_isYaoiLabel(filter.name)) return filter;
      case MihonFilterType.group:
        final child = findMihonYaoiFilter(filter.children);
        if (child != null) return child;
      case MihonFilterType.text:
      case MihonFilterType.sort:
      case MihonFilterType.header:
      case MihonFilterType.separator:
      case MihonFilterType.unknown:
        break;
    }
  }
  return null;
}

/// Devuelve una copia de los filtros con la opci��n Yaoi activada.
List<MihonFilter> selectMihonYaoiFilter(List<MihonFilter> filters) {
  final target = findMihonYaoiFilter(filters);
  if (target == null) return filters;
  return updateMihonFilter(filters, target.path, (filter) {
    switch (filter.type) {
      case MihonFilterType.select:
        final index = filter.options.indexWhere(_isYaoiLabel);
        return index < 0 ? filter : filter.copyWith(index: index);
      case MihonFilterType.checkbox:
        return filter.copyWith(checked: true);
      case MihonFilterType.triState:
        return filter.copyWith(triState: 1);
      case MihonFilterType.text:
      case MihonFilterType.sort:
      case MihonFilterType.group:
      case MihonFilterType.header:
      case MihonFilterType.separator:
      case MihonFilterType.unknown:
        return filter;
    }
  });
}

MihonFilter? findMihonFilter(List<MihonFilter> filters, String path) {
  for (final filter in filters) {
    if (filter.path == path) return filter;
    final child = findMihonFilter(filter.children, path);
    if (child != null) return child;
  }
  return null;
}

List<MihonFilter> updateMihonFilter(
  List<MihonFilter> filters,
  String path,
  MihonFilter Function(MihonFilter filter) update,
) {
  return [
    for (final filter in filters)
      if (filter.path == path)
        update(filter)
      else if (filter.children.isEmpty)
        filter
      else
        filter.copyWith(
          children: updateMihonFilter(filter.children, path, update),
        ),
  ];
}

class MihonTypeShortcut {
  const MihonTypeShortcut({
    required this.label,
    required this.path,
    required this.type,
    this.optionIndex,
  });

  final String label;
  final String path;
  final MihonFilterType type;
  final int? optionIndex;

  bool isActive(MihonFilter? filter) {
    if (filter == null) return false;
    switch (type) {
      case MihonFilterType.select:
        return filter.index == optionIndex;
      case MihonFilterType.checkbox:
        return filter.checked;
      case MihonFilterType.triState:
        return filter.triState == 1;
      case MihonFilterType.text:
      case MihonFilterType.sort:
      case MihonFilterType.group:
      case MihonFilterType.header:
      case MihonFilterType.separator:
      case MihonFilterType.unknown:
        return false;
    }
  }
}

const Map<String, String> _mihonTypeLabels = {
  'manga': 'Manga',
  'manhwa': 'Manhwa',
  'manhua': 'Manhua',
  'webtoon': 'Webtoon',
  'webtoons': 'Webtoon',
  'one-shot': 'One-shot',
  'one shot': 'One-shot',
  'oneshot': 'One-shot',
  'novel': 'Novela',
  'novela': 'Novela',
  'light novel': 'Novela ligera',
  'doujin': 'Doujin',
  'doujinshi': 'Doujin',
};

String _normalizedTypeLabel(String value) {
  return value
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'\s*\(\s*\d[\d,]*\s*\)\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
}

String? mihonTypeLabel(String value) {
  return _mihonTypeLabels[_normalizedTypeLabel(value)];
}

/// Detecta filtros que sólo sirven para elegir entre Manga, Manhwa o Manhua.
///
/// Yomu clasifica esos tipos manualmente, así que ocultamos el filtro nativo
/// de la extensión para que no vuelva a aparecer como si fuera obligatorio.
bool isMihonTypeFilter(MihonFilter filter) {
  if (filter.type != MihonFilterType.select) return false;
  final name = filter.name.trim().toLowerCase();
  final looksLikeType =
      name.contains('tipo') ||
      name.contains('type') ||
      name.contains('formato');
  if (!looksLikeType) return false;
  return filter.options.any((option) => mihonTypeLabel(option) != null);
}

/// Elimina los filtros de tipo, también dentro de grupos anidados.
List<MihonFilter> withoutMihonTypeFilters(List<MihonFilter> filters) {
  final result = <MihonFilter>[];
  for (final filter in filters) {
    if (isMihonTypeFilter(filter)) continue;
    if (filter.children.isEmpty) {
      result.add(filter);
      continue;
    }
    final children = withoutMihonTypeFilters(filter.children);
    if (children.isEmpty) continue;
    result.add(filter.copyWith(children: children));
  }
  return result;
}

List<MihonTypeShortcut> mihonTypeShortcuts(List<MihonFilter> filters) {
  final result = <MihonTypeShortcut>[];
  final seen = <String>{};

  void add(String label, MihonFilter filter, {int? optionIndex}) {
    if (!seen.add(label)) return;
    result.add(
      MihonTypeShortcut(
        label: label,
        path: filter.path,
        type: filter.type,
        optionIndex: optionIndex,
      ),
    );
  }

  void visit(MihonFilter filter) {
    switch (filter.type) {
      case MihonFilterType.select:
        for (var index = 0; index < filter.options.length; index++) {
          final label = mihonTypeLabel(filter.options[index]);
          if (label != null) add(label, filter, optionIndex: index);
        }
      case MihonFilterType.checkbox:
      case MihonFilterType.triState:
        final label = mihonTypeLabel(filter.name);
        if (label != null) add(label, filter);
      case MihonFilterType.group:
        for (final child in filter.children) {
          visit(child);
        }
      case MihonFilterType.text:
      case MihonFilterType.sort:
      case MihonFilterType.header:
      case MihonFilterType.separator:
      case MihonFilterType.unknown:
        break;
    }
  }

  for (final filter in filters) {
    visit(filter);
  }
  return result;
}

List<MihonFilter> toggleMihonTypeShortcut(
  List<MihonFilter> filters,
  MihonTypeShortcut shortcut,
) {
  return updateMihonFilter(filters, shortcut.path, (filter) {
    switch (shortcut.type) {
      case MihonFilterType.select:
        final target = shortcut.optionIndex;
        if (target == null) return filter;
        return filter.copyWith(
          index: filter.index == target ? filter.defaultIndex : target,
        );
      case MihonFilterType.checkbox:
        return filter.copyWith(checked: !filter.checked);
      case MihonFilterType.triState:
        return filter.copyWith(triState: filter.triState == 1 ? 0 : 1);
      case MihonFilterType.text:
      case MihonFilterType.sort:
      case MihonFilterType.group:
      case MihonFilterType.header:
      case MihonFilterType.separator:
      case MihonFilterType.unknown:
        return filter;
    }
  });
}

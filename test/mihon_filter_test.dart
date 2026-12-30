import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/data/models/mihon_filter.dart';

void main() {
  group('MihonFilter', () {
    test('sólo envía al host los filtros que cambiaron', () {
      final filters = mihonFiltersFromList(const [
        {'path': '0', 'type': 'header', 'name': 'Filtros'},
        {
          'path': '1',
          'type': 'select',
          'name': 'Contenido adulto',
          'options': ['Todo', 'Sí', 'No'],
          'index': 0,
        },
        {
          'path': '2',
          'type': 'checkbox',
          'name': 'Completados',
          'checked': false,
        },
      ]);

      expect(filters.fold<int>(0, (total, f) => total + f.activeCount), 0);
      expect(mihonFilterSelections(filters), isEmpty);

      var updated = updateMihonFilter(
        filters,
        '1',
        (filter) => filter.copyWith(index: 2),
      );
      updated = updateMihonFilter(
        updated,
        '2',
        (filter) => filter.copyWith(checked: true),
      );

      final selections = mihonFilterSelections(updated);
      expect(selections, hasLength(2));
      expect(selections.first, {'path': '1', 'type': 'select', 'index': 2});
      expect(selections.last, {
        'path': '2',
        'type': 'checkbox',
        'checked': true,
      });
    });

    test('detecta los tipos y alterna el género Webtoon', () {
      final filters = mihonFiltersFromList(const [
        {
          'path': '0',
          'type': 'group',
          'name': 'Géneros',
          'children': [
            {
              'path': '0.0',
              'type': 'tristate',
              'name': 'Webtoon',
              'triState': 0,
            },
            {
              'path': '0.1',
              'type': 'tristate',
              'name': 'Manhwa',
              'triState': 0,
            },
          ],
        },
      ]);

      final shortcuts = mihonTypeShortcuts(filters);
      expect(
        shortcuts.map((shortcut) => shortcut.label),
        containsAll(['Webtoon', 'Manhwa']),
      );

      final webtoon = shortcuts.firstWhere(
        (shortcut) => shortcut.label == 'Webtoon',
      );
      final updated = toggleMihonTypeShortcut(filters, webtoon);
      expect(findMihonFilter(updated, '0.0')!.triState, 1);
      expect(findMihonFilter(updated, '0.1')!.triState, 0);
      expect(mihonFilterSelections(updated).single['path'], '0.0');
    });

    test('ignora los contadores entre paréntesis al detectar tipos', () {
      final filters = mihonFiltersFromList(const [
        {
          'path': '0',
          'type': 'group',
          'name': 'Genres',
          'children': [
            {
              'path': '0.0',
              'type': 'checkbox',
              'name': 'Webtoon (0)',
              'checked': false,
            },
            {
              'path': '0.1',
              'type': 'checkbox',
              'name': 'Manhwa (1,234)',
              'checked': false,
            },
          ],
        },
      ]);

      expect(
        mihonTypeShortcuts(filters).map((shortcut) => shortcut.label),
        containsAll(['Webtoon', 'Manhwa']),
      );
    });

    test('detecta un select de tipo y vuelve al valor predeterminado', () {
      final filters = mihonFiltersFromList(const [
        {
          'path': '0',
          'type': 'select',
          'name': 'Tipo',
          'options': ['Todos', 'Manga', 'Manhwa', 'Manhua'],
          'index': 0,
        },
      ]);

      final manhwa = mihonTypeShortcuts(filters)
          .firstWhere((shortcut) => shortcut.label == 'Manhwa');
      final selected = toggleMihonTypeShortcut(filters, manhwa);
      expect(findMihonFilter(selected, '0')!.index, 2);

      final cleared = toggleMihonTypeShortcut(selected, manhwa);
      expect(findMihonFilter(cleared, '0')!.index, 0);
      expect(mihonFilterSelections(cleared), isEmpty);
    });

    test('oculta el filtro nativo de tipo, también dentro de grupos', () {
      final filters = mihonFiltersFromList(const [
        {
          'path': '0',
          'type': 'select',
          'name': 'Tipo',
          'options': ['Todos', 'Manga', 'Manhwa', 'Manhua'],
          'index': 0,
        },
        {
          'path': '1',
          'type': 'select',
          'name': 'Tipo de orden',
          'options': ['Popularidad', 'Recientes'],
          'index': 0,
        },
        {
          'path': '2',
          'type': 'group',
          'name': 'Géneros',
          'children': [
            {
              'path': '2.0',
              'type': 'select',
              'name': 'Formato',
              'options': ['Manga', 'Manhwa'],
              'index': 0,
            },
            {
              'path': '2.1',
              'type': 'checkbox',
              'name': 'Acción',
              'checked': false,
            },
          ],
        },
      ]);

      final filtered = withoutMihonTypeFilters(filters);
      expect(filtered.map((filter) => filter.name), [
        'Tipo de orden',
        'Géneros',
      ]);
      expect(filtered.last.children.map((filter) => filter.name), ['Acción']);
    });

    test('activa el género Yaoi de un select o checkbox', () {
      final selectFilters = mihonFiltersFromList(const [
        {
          'path': '0',
          'type': 'select',
          'name': 'Género',
          'options': ['Todos', 'Acción', 'Yaoi'],
          'index': 0,
        },
      ]);
      expect(findMihonYaoiFilter(selectFilters)?.path, '0');
      final selectUpdated = selectMihonYaoiFilter(selectFilters);
      expect(findMihonFilter(selectUpdated, '0')!.index, 2);
      expect(mihonFilterSelections(selectUpdated).single, {
        'path': '0',
        'type': 'select',
        'index': 2,
      });

      final checkboxFilters = mihonFiltersFromList(const [
        {
          'path': '0',
          'type': 'group',
          'name': 'Géneros',
          'children': [
            {
              'path': '0.0',
              'type': 'checkbox',
              'name': 'Boys Love',
              'checked': false,
            },
          ],
        },
      ]);
      final checkboxUpdated = selectMihonYaoiFilter(checkboxFilters);
      expect(findMihonFilter(checkboxUpdated, '0.0')!.checked, isTrue);
      expect(mihonFilterSelections(checkboxUpdated).single['path'], '0.0');
    });
  });
}

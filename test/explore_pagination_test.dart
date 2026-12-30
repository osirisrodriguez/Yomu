import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/core/utils/api_exception.dart';
import 'package:yomu/data/models/mihon_extension.dart';
import 'package:yomu/data/models/mihon_filter.dart';
import 'package:yomu/data/sources/mihon_host.dart';
import 'package:yomu/data/sources/mihon_source.dart';
import 'package:yomu/domain/models/manga_search_query.dart';
import 'package:yomu/presentation/providers/app_providers.dart';
import 'package:yomu/presentation/providers/explore_controller.dart';

class _PagedHost extends MihonHost {
  _PagedHost(this.perPage, {this.tag});
  final int perPage;
  final String? tag;
  final List<int> requested = [];

  @override
  Future<List<MihonFilter>> getFilters(String sourceId) async => const [];

  @override
  Future<Map<String, dynamic>> getDetails(String mangaId) async => {
    'id': mangaId,
    'title': mangaId,
    'contentRating': 'safe',
    'tags': [
      if (tag != null) {'id': tag, 'name': tag},
    ],
  };

  @override
  Future<MihonSearchPage> search({
    required String sourceId,
    required String query,
    required int page,
    required int pageSize,
    List<Map<String, dynamic>> filters = const [],
  }) async {
    requested.add(page);
    return MihonSearchPage(
      items: [
        for (var i = 0; i < perPage; i++)
          {
            'id': 'p$page-$i',
            'title': 'p$page-$i',
            'contentRating': 'safe',
            if (tag != null)
              'tags': [
                {'id': tag, 'name': tag},
              ],
          },
      ],
      total: 1000,
      hasMore: page < 20,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final perPage in [10, 20, 24, 60]) {
    test(
      'Explorar pide páginas consecutivas con $perPage por página',
      () async {
        SharedPreferences.setMockInitialValues({});
        final host = _PagedHost(perPage);
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
            mihonHostProvider.overrideWithValue(host),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(exploreControllerProvider.notifier);
        controller.setSource('mihon:1');
        await pumpEventQueue();
        for (var i = 0; i < 7; i++) {
          await controller.loadMore();
        }
        expect(host.requested, [1, 2, 3, 4, 5, 6, 7, 8]);
        expect(
          container.read(exploreControllerProvider).items.length,
          perPage * 8,
        );
      },
    );
  }

  test('bloquea siempre las etiquetas prohibidas', () async {
    final host = _PagedHost(5, tag: 'Shota');
    final source = MihonSource(host);
    final result = await source.search(
      const MangaSearchQuery(sourceId: 'mihon:1', includeAll: true),
    );
    expect(result.items, isEmpty);
    expect(host.requested, [1, 2, 3, 4]);
    expect(result.nextPage, 5);
    await expectLater(
      source.getDetails('x', contentRatings: const ['safe']),
      throwsA(isA<ApiException>()),
    );
  });

  test('la búsqueda reutiliza el ID que ya conoce la biblioteca', () async {
    final source = MihonSource(
      _PagedHost(1),
      knownId: (key) => key == 'id:p1-0' ? 'conocido' : null,
    );
    final result = await source.search(
      const MangaSearchQuery(sourceId: 'mihon:1'),
    );
    expect(result.items.single.id, 'conocido');
  });
}

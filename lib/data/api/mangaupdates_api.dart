import '../../core/utils/json_utils.dart';
import '../../core/utils/manga_updates_id.dart';
import '../api/api_client.dart';
import '../models/metadata.dart';

/// Cliente de MangaUpdates para lanzamientos y grupos de scanlation.
class MangaUpdatesApi {
  MangaUpdatesApi(this._client);

  final ApiClient _client;

  /// Resuelve el `series_id` por título cuando la fuente no aporta el enlace.
  Future<String?> findSeriesId(String title) async {
    final search = title.trim();
    if (search.isEmpty) return null;

    final response = await _client.post(
      '/series/search',
      body: {'search': search, 'stype': 'title'},
    );

    final results = asList(response['results']);
    if (results.isEmpty) return null;
    final record = asMap(asMap(results.first)['record']);
    final id = asInt(record['series_id']);
    return id?.toString();
  }

  Future<MangaUpdatesInfo?> getSeries(String seriesId) async {
    final numericId = resolveMangaUpdatesSeriesId(seriesId);
    if (numericId == null) return null;

    // Ambos endpoints son independientes: se lanzan a la vez. Si los grupos
    // fallan, conservamos los datos bǭsicos de la serie.
    final seriesFuture = _client.get(
      '/series/$numericId',
      cacheTtl: const Duration(minutes: 30),
    );
    final groupsFuture = _getGroups(numericId);
    final response = await seriesFuture;
    if (response.isEmpty) return null;
    final groupsResponse = await groupsFuture;

    final releases = asList(groupsResponse['release_list'])
        .map(asMap)
        .toList(growable: false);
    final latestRelease = releases.isEmpty
        ? const <String, dynamic>{}
        : releases.first;

    final groups = <String>[];
    for (final item in asList(groupsResponse['group_list'])) {
      final name = asString(asMap(item)['name']);
      if (name.isNotEmpty) groups.add(name);
    }

    // Algunas respuestas solo traen los grupos del último lanzamiento.
    if (groups.isEmpty) {
      for (final item in asList(latestRelease['groups'])) {
        final name = asString(asMap(item)['name']);
        if (name.isNotEmpty) groups.add(name);
      }
    }

    final latestChapter = asString(latestRelease['chapter']);
    final seriesChapter = asString(response['latest_chapter']);
    final latestVolume = asString(latestRelease['volume']);

    final timeAdded = asMap(latestRelease['time_added']);
    final timestamp = asInt(timeAdded['timestamp']);
    final releaseDate = timestamp == null
        ? asDate(latestRelease['release_date'])
        : DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);

    return MangaUpdatesInfo(
      latestChapter: latestChapter.isNotEmpty
          ? latestChapter
          : (seriesChapter.isEmpty ? null : seriesChapter),
      latestVolume: latestVolume.isEmpty ? null : latestVolume,
      latestReleaseAt: releaseDate,
      groups: groups,
      siteUrl: asString(response['url']).isEmpty
          ? null
          : asString(response['url']),
    );
  }

  Future<Map<String, dynamic>> _getGroups(String seriesId) async {
    try {
      return await _client.get(
        '/series/$seriesId/groups',
        cacheTtl: const Duration(minutes: 30),
      );
    } catch (_) {
      // Los grupos y lanzamientos son opcionales.
      return const <String, dynamic>{};
    }
  }
}

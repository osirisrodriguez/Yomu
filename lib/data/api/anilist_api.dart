import '../../core/utils/json_utils.dart';
import '../api/api_client.dart';
import '../models/metadata.dart';

/// Cliente GraphQL de AniList (API oficial y abierta).
class AniListApi {
  AniListApi(this._client);

  final ApiClient _client;

  static const String _mediaFields = '''
    id
    idMal
    title { romaji english native }
    coverImage { extraLarge large }
    averageScore
    meanScore
    popularity
    trending
    favourites
    genres
    siteUrl
    status
    characters(sort: [ROLE, RELEVANCE], perPage: 12) {
      edges {
        role
        node {
          id
          name { full }
          image { large }
        }
      }
    }
    recommendations(sort: RATING_DESC, perPage: 12) {
      nodes {
        mediaRecommendation {
          id
          idMal
          title { romaji english }
          coverImage { large }
          type
        }
      }
    }
  ''';

  /// Si el contenido adulto está activado se omite `isAdult` para incluir
  /// ambos tipos. Si está desactivado se fuerza `isAdult: false`.
  String _adultFilter(bool includeAdult) =>
      includeAdult ? '' : ', isAdult: false';

  Future<AniListInfo?> getManga(
    int anilistId, {
    required bool includeAdult,
  }) async {
    final query =
        '''
      query (\$id: Int) {
        Media(id: \$id, type: MANGA${_adultFilter(includeAdult)}) {
          $_mediaFields
        }
      }
    ''';

    final response = await _client.post(
      '',
      body: {
        'query': query,
        'variables': {'id': anilistId},
      },
    );

    final media = asMap(asMap(response['data'])['Media']);
    return _parseMedia(media);
  }

  /// Busca el manga por título cuando la fuente no aporta el enlace `al`.
  Future<AniListInfo?> searchManga(
    String title, {
    required bool includeAdult,
  }) async {
    final search = title.trim();
    if (search.isEmpty) return null;

    final query =
        '''
      query (\$search: String) {
        Page(page: 1, perPage: 1) {
          media(search: \$search, type: MANGA${_adultFilter(includeAdult)}) {
            $_mediaFields
          }
        }
      }
    ''';

    final response = await _client.post(
      '',
      body: {
        'query': query,
        'variables': {'search': search},
      },
    );

    final mediaList = asList(asMap(asMap(response['data'])['Page'])['media']);
    if (mediaList.isEmpty) return null;
    return _parseMedia(asMap(mediaList.first));
  }

  AniListInfo? _parseMedia(Map<String, dynamic> media) {
    if (media.isEmpty) return null;

    final genres = asList(media['genres'])
        .map((e) => e.toString())
        .toList(growable: false);

    final characters = <MetadataCharacter>[];
    for (final edge in asList(asMap(media['characters'])['edges'])) {
      final edgeMap = asMap(edge);
      final node = asMap(edgeMap['node']);
      final name = asString(asMap(node['name'])['full']);
      if (name.isEmpty) continue;
      characters.add(
        MetadataCharacter(
          name: name,
          imageUrl: asString(asMap(node['image'])['large']).isEmpty
              ? null
              : asString(asMap(node['image'])['large']),
          role: asString(edgeMap['role']),
        ),
      );
    }

    final recommendations = <MetadataRecommendation>[];
    for (final node in asList(asMap(media['recommendations'])['nodes'])) {
      final mediaRec = asMap(asMap(node)['mediaRecommendation']);
      if (mediaRec.isEmpty) continue;
      final titles = asMap(mediaRec['title']);
      final title = asString(titles['english']).isNotEmpty
          ? asString(titles['english'])
          : asString(titles['romaji']).isNotEmpty
          ? asString(titles['romaji'])
          : 'Recomendación';
      recommendations.add(
        MetadataRecommendation(
          title: title,
          coverUrl: asString(asMap(mediaRec['coverImage'])['large']).isEmpty
              ? null
              : asString(asMap(mediaRec['coverImage'])['large']),
          anilistId: asInt(mediaRec['id']),
          malId: asInt(mediaRec['idMal']),
        ),
      );
    }

    return AniListInfo(
      id: asInt(media['id']),
      malId: asInt(media['idMal']),
      score: asDouble(media['averageScore']),
      meanScore: asDouble(media['meanScore']),
      popularity: asInt(media['popularity']),
      trending: asInt(media['trending']),
      favourites: asInt(media['favourites']),
      genres: genres,
      characters: characters,
      recommendations: recommendations,
      siteUrl: asString(media['siteUrl']).isEmpty
          ? null
          : asString(media['siteUrl']),
    );
  }
}

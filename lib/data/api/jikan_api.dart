import '../../core/utils/json_utils.dart';
import '../api/api_client.dart';
import '../models/metadata.dart';

/// Cliente de Jikan (MyAnimeList) con respeto al parámetro `sfw`.
class JikanApi {
  JikanApi(this._client);

  final ApiClient _client;

  /// Resuelve el `mal_id` por título cuando la fuente no aporta el enlace.
  Future<int?> findMangaId(String title, {required bool includeAdult}) async {
    final search = title.trim();
    if (search.isEmpty) return null;

    final response = await _client.get(
      '/manga',
      query: {'q': search, 'limit': 1, if (!includeAdult) 'sfw': true},
      cacheTtl: const Duration(minutes: 30),
    );

    final results = asList(response['data']);
    if (results.isEmpty) return null;
    return asInt(asMap(results.first)['mal_id']);
  }

  Future<JikanInfo?> getManga(int malId, {required bool includeAdult}) async {
    // Las rese��as son una petici��n aparte; lanzarla junto con los detalles
    // ahorra una espera completa al abrir el manga.
    final detailsFuture = _client.get(
      '/manga/$malId',
      query: {if (!includeAdult) 'sfw': true},
      cacheTtl: const Duration(minutes: 30),
    );
    final reviewsFuture = _getReviews(malId, includeAdult: includeAdult);
    final response = await detailsFuture;

    final data = asMap(response['data']);
    if (data.isEmpty) return null;

    final reviews = await reviewsFuture;

    return JikanInfo(
      score: asDouble(data['score']),
      rank: asInt(data['rank']),
      popularity: asInt(data['popularity']),
      members: asInt(data['members']),
      favorites: asInt(data['favorites']),
      siteUrl: asString(data['url']).isEmpty ? null : asString(data['url']),
      reviews: reviews,
    );
  }

  /// Las reseñas nunca deben tumbar el detalle: si fallan se devuelve vacío.
  Future<List<JikanReview>> _getReviews(
    int malId, {
    required bool includeAdult,
  }) async {
    try {
      final response = await _client.get(
        '/manga/$malId/reviews',
        query: {'page': 1, if (!includeAdult) 'sfw': true},
        cacheTtl: const Duration(minutes: 30),
      );

      final reviews = <JikanReview>[];
      for (final item in asList(response['data']).take(3)) {
        final review = asMap(item);
        final text = asString(review['review'])
            .replaceAll(RegExp(r'<[^>]+>'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        reviews.add(
          JikanReview(
            author: asString(asMap(review['user'])['username'], 'Anónimo'),
            score: asDouble(review['score']),
            snippet: text.length > 220 ? '${text.substring(0, 220)}…' : text,
          ),
        );
      }
      return reviews;
    } catch (_) {
      return const [];
    }
  }
}

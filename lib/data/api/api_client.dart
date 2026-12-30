import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/api_exception.dart';
import '../../core/utils/json_utils.dart';
import '../../core/utils/rate_limiter.dart';
import 'api_cache.dart';

/// Cliente HTTP compartido: User-Agent, cola por segundo, caché y reintentos
/// con backoff exponencial (especialmente para HTTP 429).
class ApiClient {
  ApiClient({
    required String baseUrl,
    required int requestsPerSecond,
    required this.cache,
    Dio? dio,
  }) : _limiter = RateLimiter(requestsPerSecond),
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl,
               connectTimeout: const Duration(seconds: 30),
               receiveTimeout: const Duration(seconds: 40),
               headers: {
                 'User-Agent': AppConstants.userAgent,
                 'Accept': 'application/json',
                 'Accept-Language': 'es-ES,es;q=0.9,en;q=0.8',
               },
             ),
           );

  final Dio _dio;
  final ApiCache cache;
  final RateLimiter _limiter;
  final Map<String, Future<Map<String, dynamic>>> _inFlight = {};

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    Duration cacheTtl = const Duration(minutes: 10),
    bool forceRefresh = false,
  }) {
    final cacheKey = _cacheKey(path, query);
    if (!forceRefresh) {
      final pending = _inFlight[cacheKey];
      if (pending != null) return pending;
    }

    final future = _fetch(
      path,
      query: query,
      cacheKey: cacheKey,
      cacheTtl: cacheTtl,
      forceRefresh: forceRefresh,
    );
    if (!forceRefresh) {
      _inFlight[cacheKey] = future;
      future.then(
        (_) => _forget(cacheKey, future),
        onError: (Object _, StackTrace _) => _forget(cacheKey, future),
      );
    }
    return future;
  }

  Future<Map<String, dynamic>> _fetch(
    String path, {
    required Map<String, dynamic>? query,
    required String cacheKey,
    required Duration cacheTtl,
    required bool forceRefresh,
  }) async {
    if (!forceRefresh && cacheTtl > Duration.zero) {
      final cached = await cache.read(cacheKey, cacheTtl);
      if (cached != null) return cached;
    }

    final data = await _requestWithRetry(
      () => _dio.get<dynamic>(path, queryParameters: query),
    );
    final map = asMap(data);
    if (cacheTtl > Duration.zero) {
      await cache.write(cacheKey, map);
    }
    return map;
  }

  void _forget(String key, Future<Map<String, dynamic>> future) {
    if (identical(_inFlight[key], future)) _inFlight.remove(key);
  }

  /// Las consultas GraphQL de AniList y las búsquedas de MangaUpdates son
  /// POST de solo lectura: se deduplican y cachean igual que los GET.
  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    Duration cacheTtl = const Duration(minutes: 30),
    bool forceRefresh = false,
  }) {
    final cacheKey = _postCacheKey(path, query, body);
    if (!forceRefresh) {
      final pending = _inFlight[cacheKey];
      if (pending != null) return pending;
    }

    final future = _fetchPost(
      path,
      body: body,
      query: query,
      cacheKey: cacheKey,
      cacheTtl: cacheTtl,
      forceRefresh: forceRefresh,
    );
    if (!forceRefresh) {
      _inFlight[cacheKey] = future;
      future.then(
        (_) => _forget(cacheKey, future),
        onError: (Object _, StackTrace _) => _forget(cacheKey, future),
      );
    }
    return future;
  }

  Future<Map<String, dynamic>> _fetchPost(
    String path, {
    required Object? body,
    required Map<String, dynamic>? query,
    required String cacheKey,
    required Duration cacheTtl,
    required bool forceRefresh,
  }) async {
    if (!forceRefresh && cacheTtl > Duration.zero) {
      final cached = await cache.read(cacheKey, cacheTtl);
      if (cached != null) return cached;
    }

    final data = await _requestWithRetry(
      () => _dio.post<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(contentType: Headers.jsonContentType),
      ),
    );
    final map = asMap(data);
    if (cacheTtl > Duration.zero) {
      await cache.write(cacheKey, map);
    }
    return map;
  }

  String _cacheKey(String path, Map<String, dynamic>? query) {
    final buffer = StringBuffer('${_dio.options.baseUrl}$path');
    _writeQuery(buffer, query);
    return buffer.toString();
  }

  String _postCacheKey(String path, Map<String, dynamic>? query, Object? body) {
    final buffer = StringBuffer('POST|${_dio.options.baseUrl}$path');
    _writeQuery(buffer, query);
    if (body != null) {
      try {
        buffer.write('|body=${jsonEncode(body)}');
      } catch (_) {
        buffer.write('|body=$body');
      }
    }
    return buffer.toString();
  }

  void _writeQuery(StringBuffer buffer, Map<String, dynamic>? query) {
    if (query == null || query.isEmpty) return;
    final keys = query.keys.toList()..sort();
    for (final key in keys) {
      buffer.write('|$key=${query[key]}');
    }
  }

  Future<dynamic> _requestWithRetry(
    Future<Response<dynamic>> Function() request,
  ) async {
    var attempt = 0;

    while (true) {
      await _limiter.acquire();
      try {
        final response = await request();
        return response.data;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        final isRateLimited = status == 429;
        final isServerError = status != null && status >= 500;
        final isConnectionError =
            error.type == DioExceptionType.connectionError ||
            error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.receiveTimeout ||
            error.type == DioExceptionType.sendTimeout;

        final maxAttempts = isRateLimited
            ? 5
            : (isServerError ? 2 : (isConnectionError ? 3 : 0));

        if (attempt >= maxAttempts) {
          throw ApiException.fromDio(error);
        }

        attempt++;
        final retryAfter = error.response?.headers.value('retry-after');
        await Future<void>.delayed(
          _backoffDelay(
            attempt,
            retryAfter,
            connectionError: isConnectionError,
          ),
        );
      }
    }
  }

  Duration _backoffDelay(
    int attempt,
    String? retryAfterHeader, {
    bool connectionError = false,
  }) {
    final retryAfter = int.tryParse(retryAfterHeader ?? '');
    if (retryAfter != null && retryAfter > 0) {
      return Duration(seconds: retryAfter.clamp(1, 60));
    }
    if (connectionError) {
      return Duration(milliseconds: 600 * attempt);
    }
    final exponential = 1 << attempt;
    return Duration(seconds: exponential.clamp(1, 30));
  }
}

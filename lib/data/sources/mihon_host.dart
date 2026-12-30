import 'package:flutter/services.dart';

import '../../core/utils/api_exception.dart';
import '../../core/utils/json_utils.dart';
import '../models/mihon_extension.dart';
import '../models/mihon_filter.dart';

/// Puente con el host nativo de extensiones Mihon/Tachiyomi.
class MihonHost {
  static const MethodChannel _channel = MethodChannel('com.yomu.yomu/mihon');

  Future<List<MihonExtension>> listExtensions() async {
    final result = await _invoke<List<dynamic>>('listExtensions');
    return result
        .map((item) => MihonExtension.fromMap(asMap(item)))
        .toList(growable: false);
  }

  Future<List<MihonExtension>> installExtension() async {
    final result = await _invoke<List<dynamic>>('installExtension');
    return result
        .map((item) => MihonExtension.fromMap(asMap(item)))
        .toList(growable: false);
  }

  Future<List<MihonExtension>> installExtensionFromUrl(String url) async {
    final result = await _invoke<List<dynamic>>('installExtensionFromUrl', {
      'url': url,
    });
    return result
        .map((item) => MihonExtension.fromMap(asMap(item)))
        .toList(growable: false);
  }

  Future<List<MihonExtension>> removeExtension(String pkgName) async {
    final result = await _invoke<List<dynamic>>('removeExtension', {
      'pkgName': pkgName,
    });
    return result
        .map((item) => MihonExtension.fromMap(asMap(item)))
        .toList(growable: false);
  }

  /// Copia los APK instalados a una carpeta elegida por el usuario.
  /// Devuelve -1 si se canceló, 0 si no había APK y N si copió N archivos.
  Future<int> exportExtensions() async {
    return _invoke<int>('exportExtensions');
  }

  Future<List<MihonFilter>> getFilters(String sourceId) async {
    final result = await _invoke<List<dynamic>>('getFilters', {
      'sourceId': sourceId,
    });
    return mihonFiltersFromList(result);
  }

  Future<MihonSearchPage> search({
    required String sourceId,
    required String query,
    required int page,
    required int pageSize,
    List<Map<String, dynamic>> filters = const [],
  }) async {
    final result = asMap(
      await _invoke<Map<dynamic, dynamic>>('search', {
        'sourceId': sourceId,
        'query': query,
        'page': page,
        'pageSize': pageSize,
        'filters': filters,
      }),
    );
    return MihonSearchPage(
      items: asList(result['items'])
          .map((item) => asMap(item))
          .toList(growable: false),
      total: asInt(result['total']) ?? 0,
      hasMore: result['hasMore'] == true,
    );
  }

  Future<Map<String, dynamic>> getDetails(String mangaId) async {
    return asMap(
      await _invoke<Map<dynamic, dynamic>>('getDetails', {'mangaId': mangaId}),
    );
  }

  Future<List<Map<String, dynamic>>> getChapters(String mangaId) async {
    final result = await _invoke<List<dynamic>>('getChapters', {
      'mangaId': mangaId,
    });
    return result.map((item) => asMap(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getPages(String chapterId) async {
    final result = await _invoke<List<dynamic>>('getPages', {
      'chapterId': chapterId,
    });
    return result
        .map(
          (item) => item is Map
              ? asMap(item)
              : <String, dynamic>{'url': item.toString()},
        )
        .toList(growable: false);
  }

  Future<T> _invoke<T>(String method, [Map<String, dynamic>? arguments]) async {
    try {
      final result = await _channel.invokeMethod<dynamic>(method, arguments);
      if (result is T) return result;
      throw ApiException(
        'Respuesta inesperada del motor de extensiones ($method).',
      );
    } on MissingPluginException {
      throw ApiException(
        'Las extensiones Mihon sólo están disponibles en Android.',
      );
    } on PlatformException catch (error) {
      throw ApiException(
        error.message ?? 'No se pudo comunicar con el motor de extensiones.',
      );
    }
  }
}

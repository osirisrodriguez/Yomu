import '../../core/constants/app_constants.dart';
import '../../core/utils/api_exception.dart';
import '../../core/utils/json_utils.dart';
import '../models/mihon_repository.dart';
import 'api_client.dart';

/// Descarga y normaliza el índice de un repositorio de extensiones Mihon.
class MihonRepositoryApi {
  MihonRepositoryApi(this._client);

  final ApiClient _client;

  Future<List<MihonRepositoryExtension>> fetch({
    bool forceRefresh = false,
  }) async {
    final root = await _client.get(
      AppConstants.mihonRepositoryPath,
      cacheTtl: const Duration(hours: 12),
      forceRefresh: forceRefresh,
    );
    final extensions = parseMihonRepositoryIndex(root);
    if (extensions.isEmpty) {
      throw ApiException('El repositorio no devolvió extensiones disponibles.');
    }
    extensions.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return extensions;
  }
}

/// Acepta tanto el índice completo como la variante mínima en forma de lista.
List<MihonRepositoryExtension> parseMihonRepositoryIndex(dynamic root) {
  final entries = root is List
      ? root
      : asList(asMap(asMap(root)['extensionList'])['extensions']);
  return entries
      .map((item) => MihonRepositoryExtension.fromMap(asMap(item)))
      .where((extension) {
        return extension.pkgName.isNotEmpty &&
            extension.apkUrl.startsWith('https://');
      })
      .toList(growable: false);
}

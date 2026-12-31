import 'package:flutter/services.dart';

import '../../core/utils/api_exception.dart';
import '../../core/utils/json_utils.dart';

/// Resultado de copiar una carpeta elegida con el selector del sistema.
class LocalImportSelection {
  const LocalImportSelection({
    required this.path,
    required this.name,
    required this.fileCount,
    required this.bytes,
    this.skipped = const [],
  });

  final String path;
  final String name;
  final int fileCount;
  final int bytes;

  /// PDF que no se pudieron abrir (dañados o con contraseña).
  final List<String> skipped;
}

/// Puente nativo que copia una carpeta SAF al almacenamiento privado de la app.
class LocalImportHost {
  static const MethodChannel _channel = MethodChannel('com.yomu.yomu/mihon');

  /// Devuelve `null` si el usuario cancela el selector.
  Future<LocalImportSelection?> pickFolder() => _pick('importFolder');

  /// Permite elegir uno o varios archivos PDF, CBZ, ZIP o imágenes.
  Future<LocalImportSelection?> pickFiles() => _pick('importFiles');

  Future<LocalImportSelection?> _pick(String method) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>(method);
      if (raw == null) return null;
      final map = asMap(raw);
      final path = asString(map['path']);
      if (path.isEmpty) {
        throw ApiException('El sistema no devolvió la carpeta importada.');
      }
      return LocalImportSelection(
        path: path,
        name: asString(map['name']),
        fileCount: asInt(map['fileCount']) ?? 0,
        bytes: asInt(map['bytes']) ?? 0,
        skipped: asList(map['skipped']).map((e) => e.toString()).toList(),
      );
    } on MissingPluginException {
      throw ApiException(
        'La importación de carpetas sólo está disponible en Android.',
      );
    } on PlatformException catch (error) {
      throw ApiException(
        error.message ?? 'No se pudo importar la carpeta seleccionada.',
      );
    }
  }
}

import 'dart:async';

import 'package:dio/dio.dart';

/// Error normalizado de la capa de datos.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.isOffline = false});

  final String message;
  final int? statusCode;
  final bool isOffline;

  factory ApiException.fromDio(DioException error) {
    final status = error.response?.statusCode;
    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ApiException(
          'Sin conexión. Revisa tu red e inténtalo de nuevo.',
          statusCode: status,
          isOffline: true,
        );
      case DioExceptionType.badResponse:
        if (status == 429) {
          return ApiException(
            'Demasiadas peticiones. Espera un momento.',
            statusCode: status,
          );
        }
        return ApiException(
          'La API respondió con un error ($status).',
          statusCode: status,
        );
      default:
        return ApiException(
          error.message ?? 'Ocurrió un error inesperado.',
          statusCode: status,
        );
    }
  }

  @override
  String toString() => message;
}

/// Mensaje amigable para mostrar en la UI.
String friendlyErrorMessage(Object? error) {
  if (error is ApiException) return error.message;
  if (error is TimeoutException) {
    return 'La petición tardó demasiado. Inténtalo de nuevo.';
  }
  return 'No se pudo cargar la información. Inténtalo de nuevo.';
}

bool isOfflineError(Object? error) => error is ApiException && error.isOffline;

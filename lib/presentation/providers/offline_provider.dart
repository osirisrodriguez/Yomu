import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_providers.dart';

const _connectivity = EventChannel('com.yomu.yomu/connectivity');

/// Indica si el teléfono tiene una red disponible y avisa cuando cambia.
final networkAvailableProvider = StreamProvider<bool>(
  (ref) =>
      _connectivity.receiveBroadcastStream().map((value) => value != false),
);

/// Sólo se muestra lo que puede leerse sin red. Se activa al perder la
/// conexión o cuando el usuario lo pide para no gastar datos.
final offlineModeProvider = Provider<bool>((ref) {
  if (ref.watch(settingsProvider.select((item) => item.offlineMode))) {
    return true;
  }
  // Mientras no se conozca el estado de la red se asume que hay conexión.
  return ref.watch(networkAvailableProvider).valueOrNull == false;
});

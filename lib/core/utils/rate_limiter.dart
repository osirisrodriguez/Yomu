import 'dart:async';

/// Limitador de peticiones por segundo basado en intervalos.
///
/// Las llamadas concurrentes reservan su turno de forma síncrona antes de
/// esperar, por lo que la cola respeta el límite configurado.
class RateLimiter {
  RateLimiter(this.maxRequestsPerSecond)
    : _minInterval = Duration(
        microseconds: (1000000 / maxRequestsPerSecond).ceil(),
      );

  final int maxRequestsPerSecond;
  final Duration _minInterval;
  DateTime _lastSlot = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> acquire() async {
    final now = DateTime.now();
    final earliest = _lastSlot.add(_minInterval);
    final slot = earliest.isAfter(now) ? earliest : now;
    _lastSlot = slot;
    final wait = slot.difference(now);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
  }
}

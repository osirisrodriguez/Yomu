/// MangaDex publica el enlace `mu` como el identificador corto de la web de
/// MangaUpdates (p. ej. `y10mhma`). Ese identificador es el `series_id`
/// numérico codificado en base 36, así que lo decodificamos localmente sin
/// buscar por título.
String? resolveMangaUpdatesSeriesId(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  if (RegExp(r'^\d+$').hasMatch(trimmed)) return trimmed;

  var slug = trimmed;
  final uri = Uri.tryParse(trimmed);
  if (uri != null) {
    final segments = uri.pathSegments;
    final index = segments.indexOf('series');
    if (index >= 0 && index + 1 < segments.length) {
      slug = segments[index + 1];
    } else if (segments.isNotEmpty && !trimmed.contains('://')) {
      slug = segments.first;
    }
  }

  slug = slug.toLowerCase();
  if (slug.isEmpty || slug.length > 12) return null;

  var decoded = 0;
  for (final code in slug.codeUnits) {
    final int digit;
    if (code >= 48 && code <= 57) {
      digit = code - 48;
    } else if (code >= 97 && code <= 122) {
      digit = code - 97 + 10;
    } else {
      return null;
    }
    decoded = decoded * 36 + digit;
  }
  return decoded.toString();
}

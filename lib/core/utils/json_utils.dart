/// Helpers defensivos para leer JSON de APIs externas.
Map<String, dynamic> asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return <String, dynamic>{};
}

List<dynamic> asList(dynamic value) => value is List ? value : const [];

String asString(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString();
  return text.isEmpty ? fallback : text;
}

int? asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

double? asDouble(dynamic value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

DateTime? asDate(dynamic value) {
  final text = value?.toString();
  if (text == null || text.isEmpty) return null;
  return DateTime.tryParse(text);
}

/// Elige el texto localizado preferido (español, inglés o el primero).
String localizedText(dynamic value, {String fallback = ''}) {
  final map = asMap(value);
  if (map.isEmpty) return fallback;
  for (final key in const ['es', 'es-la', 'en']) {
    final text = map[key];
    if (text is String && text.trim().isNotEmpty) return text.trim();
  }
  for (final entry in map.entries) {
    final text = entry.value;
    if (text is String && text.trim().isNotEmpty) return text.trim();
  }
  return fallback;
}

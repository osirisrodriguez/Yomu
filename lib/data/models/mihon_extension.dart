import '../../core/utils/json_utils.dart';

const List<String> _adultSourceKeywords = [
  'hentai',
  'nhentai',
  'e-hentai',
  'exhentai',
  'hitomi',
  'fakku',
  'tsumino',
  'pururin',
  '18+',
  'adult',
  'nsfw',
  'porn',
  'erotic',
  'erotica',
  'doujin',
  'smut',
  'lewd',
  'xxx',
  'yaoi',
  'boys love',
  "boy's love",
  "boys' love",
];

/// Solo las fuentes inequívocamente adultas (hentai, yaoi/boys love) se
/// mueven a la sección +18. El flag `nsfw` y palabras amplias como `adult` o
/// `doujin` se usan para etiquetar la extensión, pero no para separar fuentes.
const List<String> _adultOnlySourceKeywords = [
  'hentai',
  'nhentai',
  'e-hentai',
  'exhentai',
  'hitomi',
  'fakku',
  'tsumino',
  'pururin',
  'yaoi',
  'boys love',
  "boy's love",
  "boys' love",
];

const List<String> _yaoiSourceKeywords = [
  'yaoi',
  'boys love',
  "boy's love",
  "boys' love",
];

const List<String> _hentaiSourceKeywords = [
  'hentai',
  'hitomi',
  'fakku',
  'tsumino',
  'pururin',
  'hanime',
  '18+',
  'xxx',
  'porn',
];

bool _looksAdult(String value) {
  final normalized = value.toLowerCase();
  return _adultSourceKeywords.any(normalized.contains);
}

bool _looksAdultOnly(String value) {
  final normalized = value.toLowerCase();
  return _adultOnlySourceKeywords.any(normalized.contains);
}

bool _looksYaoi(String value) {
  final normalized = value.toLowerCase();
  return _yaoiSourceKeywords.any(normalized.contains);
}

bool _looksHentai(String value) {
  final normalized = value.toLowerCase();
  return _hentaiSourceKeywords.any(normalized.contains);
}

bool isAdultMihonName(String value) => _looksAdult(value);

bool isYaoiMihonName(String value) => _looksYaoi(value);

bool isHentaiMihonName(String value) => _looksHentai(value);

bool isAdultMihonSource(MihonExtension extension, MihonSourceInfo source) {
  return extension.nsfw ||
      _looksAdult(extension.name) ||
      _looksAdult(extension.pkgName) ||
      _looksAdult(source.name);
}

bool isAdultOnlyMihonSource(MihonExtension extension, MihonSourceInfo source) {
  return _looksAdultOnly(extension.name) ||
      _looksAdultOnly(extension.pkgName) ||
      _looksAdultOnly(source.name);
}

/// Fuente Yaoi/Boys Love. Se envía al apartado Yaoi +18.
bool isYaoiMihonSource(MihonExtension extension, MihonSourceInfo source) {
  return _looksYaoi(extension.name) ||
      _looksYaoi(extension.pkgName) ||
      _looksYaoi(source.name);
}

/// Fuente explícitamente hentai. Se muestra en el apartado Todo +18.
bool isHentaiMihonSource(MihonExtension extension, MihonSourceInfo source) {
  return _looksHentai(extension.name) ||
      _looksHentai(extension.pkgName) ||
      _looksHentai(source.name);
}

bool isAdultMihonExtension(MihonExtension extension) {
  return extension.nsfw ||
      _looksAdult(extension.name) ||
      _looksAdult(extension.pkgName) ||
      extension.sources.any((source) => isAdultMihonSource(extension, source));
}

String _normalizeLanguage(String value) =>
    value.trim().toLowerCase().replaceAll('_', '-');

bool isSpanishMihonLanguage(String value) {
  final language = _normalizeLanguage(value);
  return language.isEmpty ||
      language == 'all' ||
      language == 'multi' ||
      language == 'es' ||
      language == 'spa' ||
      language.startsWith('es-');
}

bool isEnglishMihonLanguage(String value) {
  final language = _normalizeLanguage(value);
  return language.isEmpty ||
      language == 'all' ||
      language == 'multi' ||
      language == 'en' ||
      language == 'eng' ||
      language.startsWith('en-');
}

bool isSpanishMihonSource(MihonSourceInfo source) =>
    isSpanishMihonLanguage(source.language);

bool isEnglishMihonSource(MihonSourceInfo source) =>
    isEnglishMihonLanguage(source.language);

/// Fuente concreta expuesta por una extensión instalada.
class MihonSourceInfo {
  const MihonSourceInfo({
    required this.id,
    required this.name,
    required this.language,
    required this.supportsLatest,
  });

  final int id;
  final String name;
  final String language;
  final bool supportsLatest;

  /// Identificador usado en `MangaSearchQuery.sourceId`.
  String get sourceId => 'mihon:$id';

  String get languageLabel =>
      language.trim().isEmpty ? 'MULTI' : language.toUpperCase();

  factory MihonSourceInfo.fromMap(Map<String, dynamic> json) {
    return MihonSourceInfo(
      id: asInt(json['id']) ?? 0,
      name: asString(json['name'], 'Sin nombre'),
      language: asString(json['lang']),
      supportsLatest: json['supportsLatest'] == true,
    );
  }
}

/// Página de resultados devuelta por una fuente de extensión.
class MihonSearchPage {
  const MihonSearchPage({
    required this.items,
    required this.total,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> items;
  final int total;
  final bool hasMore;
}

/// Extensión Mihon/Tachiyomi instalada en la app.
class MihonExtension {
  const MihonExtension({
    required this.pkgName,
    required this.name,
    required this.versionName,
    required this.versionCode,
    required this.sources,
    this.nsfw = false,
    this.error,
  });

  final String pkgName;
  final String name;
  final String versionName;
  final int versionCode;
  final List<MihonSourceInfo> sources;
  final bool nsfw;
  final String? error;

  bool get isBroken => sources.isEmpty;

  bool get isAdult => isAdultMihonExtension(this);

  bool get isAdultOnly =>
      _looksAdultOnly(name) ||
      _looksAdultOnly(pkgName) ||
      sources.any((source) => isAdultOnlyMihonSource(this, source));

  factory MihonExtension.fromMap(Map<String, dynamic> json) {
    final error = asString(json['error']);
    return MihonExtension(
      pkgName: asString(json['pkgName']),
      name: asString(json['name'], 'Extensión'),
      versionName: asString(json['versionName']),
      versionCode: asInt(json['versionCode']) ?? 0,
      sources: asList(json['sources'])
          .map((item) => MihonSourceInfo.fromMap(asMap(item)))
          .where((source) => source.id != 0)
          .toList(growable: false),
      nsfw: json['nsfw'] == true,
      error: error.isEmpty ? null : error,
    );
  }
}

import '../../core/utils/json_utils.dart';
import 'mihon_extension.dart';

/// Fuente incluida en una extensión del repositorio.
class MihonRepositorySource {
  const MihonRepositorySource({
    required this.id,
    required this.name,
    required this.language,
    required this.homeUrl,
  });

  final String id;
  final String name;
  final String language;
  final String homeUrl;

  String get languageLabel =>
      language.trim().isEmpty ? 'MULTI' : language.toUpperCase();

  factory MihonRepositorySource.fromMap(Map<String, dynamic> json) {
    return MihonRepositorySource(
      id: asString(json['id']),
      name: asString(json['name'], 'Fuente'),
      language: asString(json['language']),
      homeUrl: asString(json['homeUrl']),
    );
  }
}

/// Extensión disponible para descargar desde un repositorio Mihon.
class MihonRepositoryExtension {
  const MihonRepositoryExtension({
    required this.name,
    required this.pkgName,
    required this.apkUrl,
    required this.iconUrl,
    required this.versionName,
    required this.versionCode,
    required this.contentWarning,
    required this.sources,
  });

  final String name;
  final String pkgName;
  final String apkUrl;
  final String iconUrl;
  final String versionName;
  final int versionCode;
  final String contentWarning;
  final List<MihonRepositorySource> sources;

  bool get isNsfw => contentWarning.toUpperCase().contains('NSFW');

  bool get isAdult =>
      isNsfw ||
      isAdultMihonName(name) ||
      isAdultMihonName(pkgName) ||
      sources.any((source) => isAdultMihonName(source.name));

  bool get hasSpanish =>
      sources.any((source) => isSpanishMihonLanguage(source.language));

  bool get hasEnglish =>
      sources.any((source) => isEnglishMihonLanguage(source.language));

  String get versionLabel =>
      versionName.trim().isEmpty ? 'v$versionCode' : 'v$versionName';

  String get languageLabel {
    final languages =
        sources
            .map((source) => source.language.trim().toUpperCase())
            .where((language) => language.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    if (languages.isEmpty) return 'MULTI';
    if (languages.contains('ALL') || languages.length > 3) return 'MULTI';
    return languages.join(' · ');
  }

  String get sourceSummary {
    final names = sources
        .map((source) => source.name.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    if (names.isEmpty) return 'Sin fuentes declaradas';
    if (names.length <= 2) return names.join(' · ');
    return '${names.take(2).join(' · ')} +${names.length - 2}';
  }

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final haystack = [
      name,
      pkgName,
      versionName,
      for (final source in sources) ...[
        source.name,
        source.language,
        source.homeUrl,
      ],
    ].join(' ').toLowerCase();
    return haystack.contains(normalized);
  }

  factory MihonRepositoryExtension.fromMap(Map<String, dynamic> json) {
    final resources = asMap(json['resources']);
    return MihonRepositoryExtension(
      name: asString(json['name'], 'Extensión'),
      pkgName: asString(json['packageName']),
      apkUrl: asString(resources['apkUrl']),
      iconUrl: asString(resources['iconUrl']),
      versionName: asString(json['versionName']),
      versionCode: asInt(json['versionCode']) ?? 0,
      contentWarning: asString(json['contentWarning']),
      sources: asList(json['sources'])
          .map((item) => MihonRepositorySource.fromMap(asMap(item)))
          .where((source) => source.name.isNotEmpty)
          .toList(growable: false),
    );
  }
}

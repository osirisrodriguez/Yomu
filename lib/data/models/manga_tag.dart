import '../../core/utils/json_utils.dart';

/// Etiqueta/género de MangaDex.
class MangaTag {
  const MangaTag({required this.id, required this.name, required this.group});

  final String id;
  final String name;
  final String group;

  bool get isGenre => group == 'genre';

  factory MangaTag.fromJson(Map<String, dynamic> json) {
    final attributes = asMap(json['attributes']);
    return MangaTag(
      id: asString(json['id']),
      name: localizedText(attributes['name'], fallback: 'Sin nombre'),
      group: asString(attributes['group']),
    );
  }

  Map<String, dynamic> toStorageJson() => {
    'id': id,
    'name': name,
    'group': group,
  };

  factory MangaTag.fromStorageJson(Map<String, dynamic> json) => MangaTag(
    id: asString(json['id']),
    name: asString(json['name']),
    group: asString(json['group']),
  );
}

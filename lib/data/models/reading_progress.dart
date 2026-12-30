import '../../core/utils/json_utils.dart';
import 'manga.dart';

/// Progreso de lectura guardado localmente.
class ReadingProgress {
  const ReadingProgress({
    required this.manga,
    required this.chapterId,
    required this.chapterNumber,
    required this.chapterTitle,
    required this.language,
    required this.readAt,
    this.page = 0,
    this.viewedAt,
  });

  final Manga manga;
  final String chapterId;
  final String chapterNumber;
  final String chapterTitle;
  final String language;
  final DateTime readAt;

  /// Índice de la última página vista (base 0).
  final int page;

  /// Momento en el que el manga se movió a la lista de vistos. `null` cuando
  /// la entrada pertenece al historial de lectura.
  final DateTime? viewedAt;

  bool get isViewed => viewedAt != null;

  /// Fecha usada para ordenar y mostrar la actividad reciente.
  DateTime get lastActivityAt => viewedAt ?? readAt;

  String get key => '${manga.id}:$chapterId';

  ReadingProgress copyWith({
    Manga? manga,
    int? page,
    DateTime? readAt,
    DateTime? viewedAt,
    bool clearViewedAt = false,
  }) {
    return ReadingProgress(
      manga: manga ?? this.manga,
      chapterId: chapterId,
      chapterNumber: chapterNumber,
      chapterTitle: chapterTitle,
      language: language,
      readAt: readAt ?? this.readAt,
      page: page ?? this.page,
      viewedAt: clearViewedAt ? null : (viewedAt ?? this.viewedAt),
    );
  }

  Map<String, dynamic> toStorageJson() => {
    'manga': manga.toStorageJson(),
    'chapterId': chapterId,
    'chapterNumber': chapterNumber,
    'chapterTitle': chapterTitle,
    'language': language,
    'readAt': readAt.toIso8601String(),
    'page': page,
    'viewedAt': viewedAt?.toIso8601String(),
  };

  factory ReadingProgress.fromStorageJson(Map<String, dynamic> json) {
    final page = asInt(json['page']) ?? 0;
    return ReadingProgress(
      manga: Manga.fromStorageJson(asMap(json['manga'])),
      chapterId: asString(json['chapterId']),
      chapterNumber: asString(json['chapterNumber']),
      chapterTitle: asString(json['chapterTitle']),
      language: asString(json['language'], 'es'),
      readAt: asDate(json['readAt']) ?? DateTime.now(),
      page: page < 0 ? 0 : page,
      viewedAt: asDate(json['viewedAt']),
    );
  }
}

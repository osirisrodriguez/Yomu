/// Interpreta nombres de archivo como "Naruto - Cap. 12 [Fansub].pdf".
class ChapterFileName {
  const ChapterFileName({
    required this.series,
    this.number,
    this.volume,
    this.chapterKey = '',
  });

  /// Título de la obra, o vacío si el nombre sólo indica el capítulo.
  final String series;
  final String? number;
  final String? volume;

  /// Identifica el capítulo dentro de su obra: "Cap. 09 [Fansub]" y "9" dan la
  /// misma clave, pero "Cap 9 parte 2" o "Tomo 9" dan otra.
  final String chapterKey;

  /// Clave para agrupar variantes del mismo título.
  String get seriesKey => titleKey(series);

  static String titleKey(String title) =>
      _fold(title).replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

  static String _fold(String value) => value
      .toLowerCase()
      .split('')
      .map((char) => _accents[char] ?? char)
      .join();

  static const _accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
  };

  static const _number = r'(\d+(?:[.,]\d+)?)';

  static final _chapter = RegExp(
    '(?<![\\p{L}\\p{N}])(?:(?:cap[ií]tulo|cap|chapter|chap|ch|episodio|'
    'episode|ep)s?[\\s.\\-#]*|c|#\\s*|n[º°]\\s*)$_number',
    caseSensitive: false,
    unicode: true,
  );
  static final _volume = RegExp(
    '(?<![\\p{L}\\p{N}])(?:(?:volumen|volume|vol|tomo)[\\s.\\-#]*|[vt])$_number',
    caseSensitive: false,
    unicode: true,
  );
  static final _trailing = RegExp(
    '(?<![\\p{L}\\p{N}.,])$_number(?:\\s*[-–]\\s*\\d+)?'
    '\\s*(?:final|fin|end)?\\s*\$',
    caseSensitive: false,
    unicode: true,
  );
  static final _part = RegExp(
    r'(?<![\p{L}\p{N}])(?:parte|part|pt)[\s.\-]*(\d+)',
    caseSensitive: false,
    unicode: true,
  );
  static final _leading = RegExp(r'^\d+(?:[.,]\d+)?(?:[\s.\-]|$)');
  static final _noise = RegExp(r'\[[^\]]*\]|\([^)]*\)|\{[^}]*\}|@\w+');

  /// [name] debe venir sin extensión.
  factory ChapterFileName.parse(String name) {
    var text = _tidy(name.replaceAll(_noise, ' '));
    if (text.isEmpty) text = _tidy(name);

    final chapter = _chapter.firstMatch(text);
    final volume = _volume.firstMatch(text);
    if (chapter != null || volume != null) {
      final starts = [?chapter?.start, ?volume?.start];
      final start = starts.reduce((a, b) => a < b ? a : b);
      return ChapterFileName(
        series: _trim(text.substring(0, start)),
        number: _normalize((chapter ?? volume)!.group(1)!),
        volume: volume == null ? null : _normalize(volume.group(1)!),
        chapterKey: _keyOf(text.substring(start), name),
      );
    }

    // "01 - El comienzo" es un capítulo con título, no una obra.
    final leading = _leading.firstMatch(text);
    final trailing = _trailing.firstMatch(text);
    if (trailing != null && (leading == null || trailing.start == 0)) {
      return ChapterFileName(
        series: _trim(text.substring(0, trailing.start)),
        number: _normalize(trailing.group(1)!),
        chapterKey: _keyOf('c${text.substring(trailing.start)}', name),
      );
    }
    if (leading != null) {
      return ChapterFileName(
        series: '',
        number: _normalize(RegExp(_number).firstMatch(text)!.group(1)!),
        chapterKey: _keyOf('c$text', name),
      );
    }
    return ChapterFileName(series: _trim(text));
  }

  static String _keyOf(String text, String name) {
    final part = _part.firstMatch(name)?.group(1);
    final key = _fold(text.replaceAll(_part, ' '))
        .replaceAllMapped(_volume, (match) => ' v${match.group(1)} ')
        .replaceAllMapped(_chapter, (match) => ' c${match.group(1)} ')
        .replaceAllMapped(
          RegExp(r'(\d+)(?:[.,](\d+))?'),
          (match) => [
            BigInt.parse(match.group(1)!).toString(),
            ?match.group(2),
          ].join('.'),
        )
        .replaceAll(RegExp(r'[^\p{L}\p{N}.]+', unicode: true), ' ')
        .trim();
    return part == null ? key : '$key p${BigInt.parse(part)}';
  }

  static String _normalize(String number) => number.replaceAll(',', '.');

  static String _tidy(String value) =>
      _trim(value.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' '));

  static String _trim(String value) =>
      value.replaceAll(RegExp(r'^[\s\-–.,:|]+|[\s\-–.,:|]+$'), '');
}

import '../../data/models/chapter.dart';

final RegExp _numberPattern = RegExp(r'(\d+(?:[.,]\d+)?)');
final RegExp _chapterLabelPattern = RegExp(
  r'(?:cap[ií]tulo|chapter|ch\.?|episodio|ep\.?)\s*(\d+(?:[.,]\d+)?)',
  caseSensitive: false,
);

/// Número de capítulo interpretado desde `chapter` o, si falta, desde el
/// título. Devuelve `null` cuando no hay un número reconocible.
double? chapterNumberValue(Chapter chapter) {
  final number = chapter.chapter?.trim() ?? '';
  if (number.isNotEmpty) {
    final match = _numberPattern.firstMatch(number);
    if (match != null) {
      final value = double.tryParse(match.group(1)!.replaceAll(',', '.'));
      if (value != null) return value;
    }
  }

  final title = chapter.title.trim();
  if (title.isEmpty) return null;
  // Algunos títulos incluyen antes el tomo o el año ("Vol. 2 Chapter 10");
  // se prioriza la etiqueta de capítulo para no ordenar por ese número.
  final labeled = _chapterLabelPattern.firstMatch(title);
  final match = labeled ?? _numberPattern.firstMatch(title);
  if (match == null) return null;
  return double.tryParse(match.group(1)!.replaceAll(',', '.'));
}

int compareChapters(Chapter a, Chapter b) {
  final aNumber = chapterNumberValue(a);
  final bNumber = chapterNumberValue(b);
  if (aNumber != null && bNumber != null) {
    final comparison = aNumber.compareTo(bNumber);
    if (comparison != 0) return comparison;
  } else if (aNumber != null) {
    return -1;
  } else if (bNumber != null) {
    return 1;
  }

  final aDate = a.publishAt;
  final bDate = b.publishAt;
  if (aDate != null && bDate != null) {
    final comparison = aDate.compareTo(bDate);
    if (comparison != 0) return comparison;
  } else if (aDate != null) {
    return -1;
  } else if (bDate != null) {
    return 1;
  }

  return a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase());
}

/// Devuelve una copia ordenada por número de capítulo (o fecha de publicación
/// cuando la fuente no informa del número).
List<Chapter> sortChapters(
  Iterable<Chapter> chapters, {
  bool ascending = true,
}) {
  final ordered = chapters.toList(growable: false)..sort(compareChapters);
  return ascending ? ordered : ordered.reversed.toList(growable: false);
}

/// Capítulos inmediatamente anterior y siguiente en orden de lectura, tomando
/// [current] como referencia. El "siguiente" siempre es el número mayor más
/// cercano, sin importar cómo haya entregado la lista la extensión.
({Chapter? previous, Chapter? next}) chapterNeighbors(
  List<Chapter> chapters,
  Chapter current,
) {
  final ordered = sortChapters(chapters);
  final currentNumber = chapterNumberValue(current);

  if (currentNumber != null) {
    Chapter? previous;
    Chapter? next;
    double? previousNumber;
    double? nextNumber;
    for (final candidate in ordered) {
      if (candidate.id == current.id) continue;
      final number = chapterNumberValue(candidate);
      if (number == null) continue;
      if (number < currentNumber) {
        if (previousNumber == null || number > previousNumber) {
          previous = candidate;
          previousNumber = number;
        }
      } else if (number > currentNumber) {
        if (nextNumber == null || number < nextNumber) {
          next = candidate;
          nextNumber = number;
        }
      }
    }
    if (previous != null || next != null) {
      if (next == null) {
        final index = ordered.indexWhere((chapter) => chapter.id == current.id);
        if (index >= 0 && index < ordered.length - 1) {
          final candidate = ordered[index + 1];
          if (chapterNumberValue(candidate) == null) next = candidate;
        }
      }
      return (previous: previous, next: next);
    }
  }

  final index = ordered.indexWhere((chapter) => chapter.id == current.id);
  if (index < 0) return (previous: null, next: null);
  return (
    previous: index > 0 ? ordered[index - 1] : null,
    next: index < ordered.length - 1 ? ordered[index + 1] : null,
  );
}

import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';

/// Modo de lectura preferido.
enum ReadingMode { vertical, horizontal }

/// Proveedor de metadatos preferido. `all` consulta los tres en paralelo.
enum MetadataSource { all, anilist, jikan, mangaupdates }

/// Ajustes persistidos con SharedPreferences.
@immutable
class UserSettings {
  const UserSettings({
    this.ageConfirmed = false,
    this.ageGateShown = false,
    this.adultSectionUnlocked = false,
    this.enabledRatings = const {'safe', 'suggestive'},
    this.hideAdultHistory = false,
    this.chapterLanguage = 'es',
    this.readingMode = ReadingMode.vertical,
    this.chaptersAscending = true,
    this.autoNextChapter = true,
    this.metadataSource = MetadataSource.all,
    this.offlineMode = false,
  });

  final bool ageConfirmed;
  final bool ageGateShown;

  /// Habilita el acceso separado a fuentes y contenido +18.
  final bool adultSectionUnlocked;
  final Set<String> enabledRatings;

  /// Modo privacidad del historial: oculta los elementos marcados
  /// manualmente. Al desactivarlo se pueden volver a ver.
  final bool hideAdultHistory;
  final String chapterLanguage;
  final ReadingMode readingMode;

  /// Coloca primero los capítulos con número menor.
  final bool chaptersAscending;

  /// Abre el siguiente capítulo al llegar al final del actual.
  final bool autoNextChapter;
  final MetadataSource metadataSource;

  /// Modo sin internet activado a mano, aunque haya conexión.
  final bool offlineMode;

  /// Indica si una clasificación concreta está permitida con los ajustes
  /// actuales. Se usa para bloquear accesos directos a contenido restringido.
  bool allowsContentRating(String rating) =>
      effectiveContentRatings.contains(rating);

  /// Clasificaciones que realmente se enviarán a la API.
  ///
  /// Sin confirmación de edad sólo se permiten `safe` y `suggestive`, incluso
  /// si el usuario activó otros interruptores previamente.
  List<String> get effectiveContentRatings {
    final allowed = ageConfirmed
        ? AppConstants.allContentRatings
        : AppConstants.nonAdultContentRatings;
    final selected = allowed
        .where(enabledRatings.contains)
        .toList(growable: false);
    return selected.isEmpty ? const ['safe'] : selected;
  }

  /// Clasificaciones de la sección general (nunca incluye +18).
  List<String> get generalContentRatings {
    final selected = effectiveContentRatings
        .where(AppConstants.nonAdultContentRatings.contains)
        .toList(growable: false);
    return selected.isEmpty ? const ['safe'] : selected;
  }

  /// Clasificaciones de la sección oculta +18.
  List<String> get adultContentRatings {
    if (!ageConfirmed) return const [];
    return enabledRatings
        .where(AppConstants.adultContentRatings.contains)
        .toList(growable: false);
  }

  /// Copia de los ajustes que nunca expone contenido +18 fuera de su sección.
  UserSettings get generalOnly => copyWith(
    enabledRatings: enabledRatings
        .where(AppConstants.nonAdultContentRatings.contains)
        .toSet(),
  );

  bool get includeAdultContent =>
      ageConfirmed &&
      (enabledRatings.contains('erotica') ||
          enabledRatings.contains('pornographic'));

  UserSettings copyWith({
    bool? ageConfirmed,
    bool? ageGateShown,
    bool? adultSectionUnlocked,
    Set<String>? enabledRatings,
    bool? hideAdultHistory,
    String? chapterLanguage,
    ReadingMode? readingMode,
    bool? chaptersAscending,
    bool? autoNextChapter,
    MetadataSource? metadataSource,
    bool? offlineMode,
  }) {
    return UserSettings(
      ageConfirmed: ageConfirmed ?? this.ageConfirmed,
      ageGateShown: ageGateShown ?? this.ageGateShown,
      adultSectionUnlocked: adultSectionUnlocked ?? this.adultSectionUnlocked,
      enabledRatings: enabledRatings ?? this.enabledRatings,
      hideAdultHistory: hideAdultHistory ?? this.hideAdultHistory,
      chapterLanguage: chapterLanguage ?? this.chapterLanguage,
      readingMode: readingMode ?? this.readingMode,
      chaptersAscending: chaptersAscending ?? this.chaptersAscending,
      autoNextChapter: autoNextChapter ?? this.autoNextChapter,
      metadataSource: metadataSource ?? this.metadataSource,
      offlineMode: offlineMode ?? this.offlineMode,
    );
  }

  Map<String, dynamic> toJson() => {
    'ageConfirmed': ageConfirmed,
    'ageGateShown': ageGateShown,
    'adultSectionUnlocked': adultSectionUnlocked,
    'enabledRatings': enabledRatings.toList(),
    'hideAdultHistory': hideAdultHistory,
    'chapterLanguage': chapterLanguage,
    'readingMode': readingMode.name,
    'chaptersAscending': chaptersAscending,
    'autoNextChapter': autoNextChapter,
    'metadataSource': metadataSource.name,
    'offlineMode': offlineMode,
  };

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    final ratings =
        (json['enabledRatings'] as List?)
            ?.map((e) => e.toString())
            .where(AppConstants.allContentRatings.contains)
            .toSet() ??
        const {'safe', 'suggestive'};
    final ageConfirmed = json['ageConfirmed'] == true;
    return UserSettings(
      ageConfirmed: ageConfirmed,
      ageGateShown: json['ageGateShown'] == true,
      adultSectionUnlocked:
          ageConfirmed && json['adultSectionUnlocked'] == true,
      enabledRatings: ratings.isEmpty ? const {'safe'} : ratings,
      hideAdultHistory: json['hideAdultHistory'] == true,
      chapterLanguage:
          AppConstants.chapterLanguages.contains(json['chapterLanguage'])
          ? json['chapterLanguage'].toString()
          : 'es',
      readingMode: ReadingMode.values.firstWhere(
        (mode) => mode.name == json['readingMode'],
        orElse: () => ReadingMode.vertical,
      ),
      chaptersAscending: json['chaptersAscending'] != false,
      autoNextChapter: json['autoNextChapter'] != false,
      metadataSource: MetadataSource.values.firstWhere(
        (source) => source.name == json['metadataSource'],
        orElse: () => MetadataSource.all,
      ),
      offlineMode: json['offlineMode'] == true,
    );
  }
}

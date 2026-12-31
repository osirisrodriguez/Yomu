import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/data/models/user_settings.dart';

void main() {
  group('UserSettings', () {
    test('sin confirmar edad sólo permite contenido no adulto', () {
      const settings = UserSettings(
        enabledRatings: {'safe', 'suggestive', 'erotica', 'pornographic'},
      );

      expect(settings.effectiveContentRatings, ['safe', 'suggestive']);
      expect(settings.includeAdultContent, isFalse);
    });

    test('con edad confirmada permite las cuatro clasificaciones', () {
      const settings = UserSettings(
        ageConfirmed: true,
        enabledRatings: {'safe', 'suggestive', 'erotica', 'pornographic'},
      );

      expect(settings.effectiveContentRatings, [
        'safe',
        'suggestive',
        'erotica',
        'pornographic',
      ]);
      expect(settings.includeAdultContent, isTrue);
    });

    test('bloquea clasificaciones no incluidas en los filtros efectivos', () {
      const settings = UserSettings(
        ageConfirmed: true,
        enabledRatings: {'safe', 'suggestive'},
      );

      expect(settings.allowsContentRating('safe'), isTrue);
      expect(settings.allowsContentRating('suggestive'), isTrue);
      expect(settings.allowsContentRating('erotica'), isFalse);
      expect(settings.allowsContentRating('pornographic'), isFalse);
    });

    test('serializa y recupera ajustes', () {
      const settings = UserSettings(
        ageConfirmed: true,
        ageGateShown: true,
        enabledRatings: {'safe', 'erotica'},
        hideAdultHistory: true,
        chapterLanguage: 'en',
        readingMode: ReadingMode.horizontal,
        chaptersAscending: false,
        metadataSource: MetadataSource.jikan,
        offlineMode: true,
      );

      final restored = UserSettings.fromJson(settings.toJson());
      expect(restored.ageConfirmed, isTrue);
      expect(restored.enabledRatings, {'safe', 'erotica'});
      expect(restored.hideAdultHistory, isTrue);
      expect(restored.chapterLanguage, 'en');
      expect(restored.readingMode, ReadingMode.horizontal);
      expect(restored.chaptersAscending, isFalse);
      expect(restored.metadataSource, MetadataSource.jikan);
      expect(restored.offlineMode, isTrue);
      expect(UserSettings.fromJson({}).offlineMode, isFalse);
    });

    test('ordena los capítulos de menor a mayor por defecto', () {
      expect(const UserSettings().chaptersAscending, isTrue);
      expect(UserSettings.fromJson({}).chaptersAscending, isTrue);
    });

    test('permite guardar el idioma "todos" y descarta idiomas inválidos', () {
      const allLanguages = UserSettings(chapterLanguage: '');
      expect(
        UserSettings.fromJson(allLanguages.toJson()).chapterLanguage,
        isEmpty,
      );

      final invalid = UserSettings.fromJson({'chapterLanguage': 'xx'});
      expect(invalid.chapterLanguage, 'es');
    });
  });
}

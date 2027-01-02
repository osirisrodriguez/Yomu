import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/core/constants/app_constants.dart';
import 'package:yomu/presentation/providers/app_providers.dart';

void main() {
  test('confirmar la edad abre todo y el modo seguro lo cierra', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(settingsProvider.notifier);

    await controller.confirmAge();
    var settings = container.read(settingsProvider);
    expect(settings.adultSectionUnlocked, isTrue);
    expect(settings.effectiveContentRatings, AppConstants.allContentRatings);

    await controller.completeAgeGate(confirmed: false);
    settings = container.read(settingsProvider);
    expect(settings.adultSectionUnlocked, isFalse);
    expect(settings.effectiveContentRatings, ['safe', 'suggestive']);
  });
}

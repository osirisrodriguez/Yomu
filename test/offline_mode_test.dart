import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomu/data/models/local_manga.dart';
import 'package:yomu/data/models/manga.dart';
import 'package:yomu/data/repositories/local_library_store.dart';
import 'package:yomu/data/sources/local_import_host.dart';
import 'package:yomu/presentation/providers/app_providers.dart';
import 'package:yomu/presentation/providers/local_library_provider.dart';
import 'package:yomu/presentation/providers/offline_provider.dart';
import 'package:yomu/presentation/screens/explore_screen.dart';
import 'package:yomu/presentation/screens/home_screen.dart';

class _Store extends LocalLibraryStore {
  _Store() : super(LocalImportHost());

  @override
  Future<List<LocalMangaRecord>> records() async => [
    LocalMangaRecord(
      manga: const Manga(id: 'local:1:0', title: 'Naruto', sourceId: 'local'),
      directory: '',
      chapters: const [],
      importedAt: DateTime(2026),
    ),
  ];
}

void main() {
  late StreamController<bool> network;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    network = StreamController<bool>();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        localLibraryStoreProvider.overrideWithValue(_Store()),
        mihonExtensionsProvider.overrideWith((ref) async => const []),
        networkAvailableProvider.overrideWith((ref) => network.stream),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    network.close();
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  test('se activa sin red o a mano', () async {
    container.listen(offlineModeProvider, (_, _) {});
    bool offline() => container.read(offlineModeProvider);
    expect(offline(), isFalse);
    network.add(false);
    await pumpEventQueue();
    expect(offline(), isTrue);
    network.add(true);
    await pumpEventQueue();
    expect(offline(), isFalse);
    await container.read(settingsProvider.notifier).setOfflineMode(true);
    expect(offline(), isTrue);
  });

  testWidgets('Inicio muestra los importados y vuelve al reconectar', (
    tester,
  ) async {
    await show(tester, const HomeScreen());
    expect(find.text('Disponible ahora'), findsOneWidget);
    expect(find.text('Naruto'), findsNothing);

    network.add(false);
    await tester.pump();
    await tester.pump();
    expect(find.text('Disponible ahora'), findsNothing);
    expect(find.text('Disponibles sin internet'), findsOneWidget);
    expect(find.text('Naruto'), findsOneWidget);
    expect(find.textContaining('No hay conexión'), findsOneWidget);

    network.add(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('Disponible ahora'), findsOneWidget);
  });

  testWidgets('el interruptor de Inicio activa y desactiva el modo', (
    tester,
  ) async {
    await show(tester, const HomeScreen());
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Naruto'), findsOneWidget);
    expect(container.read(settingsProvider).offlineMode, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Naruto'), findsNothing);
  });

  testWidgets('Explorar ofrece los mangas importados', (tester) async {
    await container.read(settingsProvider.notifier).setOfflineMode(true);
    await show(tester, const ExploreScreen());
    expect(find.text('Explorar necesita internet'), findsOneWidget);
  });
}

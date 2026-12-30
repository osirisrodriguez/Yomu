import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yomu/presentation/widgets/vertical_page_list.dart';

/// Imagen cuyo momento de carga controla la prueba.
class _FakeImage extends ImageProvider<_FakeImage> {
  final Completer<ImageInfo> completer = Completer<ImageInfo>();

  @override
  Future<_FakeImage> obtainKey(ImageConfiguration configuration) async => this;

  @override
  ImageStreamCompleter loadImage(_FakeImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(completer.future);
}

Future<ui.Image> _image(int width, int height) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.white, BlendMode.src);
  return recorder.endRecording().toImage(width, height);
}

class _Page {
  _Page(this.id);
  final String id;
  final _FakeImage image = _FakeImage();
}

void main() {
  final key = GlobalKey<VerticalPageListState>();
  late List<int> reported;

  setUp(() => reported = []);

  List<_Page> chapter(String name, int count) => [
    for (var i = 0; i < count; i++) _Page('$name#$i'),
  ];

  Future<void> show(WidgetTester tester, List<_Page> pages, {int initial = 0}) {
    return tester.pumpWidget(
      MaterialApp(
        home: VerticalPageList(
          key: key,
          initialIndex: initial,
          onPageChanged: reported.add,
          placeholder: const SizedBox.expand(),
          errorBuilder: (_) => const Text('error'),
          pageBuilder: (_, image) => image,
          pages: [
            for (final page in pages)
              VerticalPage(id: page.id, image: page.image),
          ],
        ),
      ),
    );
  }

  Future<void> load(WidgetTester tester, _Page page, int height) async {
    final image = await tester.runAsync(() => _image(100, height));
    page.image.completer.complete(ImageInfo(image: image!));
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  double top(WidgetTester tester, String id) =>
      tester.getTopLeft(find.byKey(ValueKey(id), skipOffstage: false)).dy;

  testWidgets('abre exactamente en la página guardada', (tester) async {
    await show(tester, chapter('b', 30), initial: 17);
    expect(top(tester, 'b#17'), 0);
  });

  testWidgets('anteponer y anexar capítulos no mueve la lectura', (
    tester,
  ) async {
    final current = chapter('b', 5);
    await show(tester, current, initial: 2);
    await tester.drag(find.byKey(key), const Offset(0, -150));
    await tester.pumpAndSettle();
    final before = top(tester, 'b#2');

    await show(tester, [...chapter('a', 40), ...current, ...chapter('c', 40)]);
    await tester.pump();
    expect(top(tester, 'b#2'), before);

    reported.clear();
    await tester.drag(find.byKey(key), const Offset(0, -30));
    await tester.pumpAndSettle();
    // Sigue en el capítulo b: ni vuelve a "a" ni salta al final.
    expect(reported.toSet().difference({42, 43}), isEmpty);
  });

  testWidgets('una página superior que carga tarde no empuja la lectura', (
    tester,
  ) async {
    final pages = chapter('b', 10);
    await show(tester, pages);
    // 800 de ancho x 1.4 = 1120 por página.
    await tester.drag(find.byKey(key), const Offset(0, -1300));
    await tester.pumpAndSettle();
    final before = top(tester, 'b#1');
    expect(find.byKey(const ValueKey('b#0'), skipOffstage: false), findsOne);

    await load(tester, pages[0], 400);
    expect(top(tester, 'b#1'), closeTo(before, 0.5));
  });

  testWidgets('cargar el capítulo anterior no empuja la lectura', (
    tester,
  ) async {
    final previous = chapter('a', 5);
    await show(tester, [...previous, ...chapter('b', 5)], initial: 5);
    await tester.pump();
    final before = top(tester, 'b#0');
    await load(tester, previous.last, 900);
    expect(top(tester, 'b#0'), closeTo(before, 0.5));
    expect(reported, isEmpty);
  });

  testWidgets('durante un impulso, las cargas no provocan saltos', (
    tester,
  ) async {
    final pages = chapter('b', 30);
    await show(tester, pages);
    await tester.drag(find.byKey(key), const Offset(0, -1300));
    await tester.pumpAndSettle();
    await tester.fling(find.byKey(key), const Offset(0, -60), 900);
    await tester.pump(const Duration(milliseconds: 16));
    final before = top(tester, 'b#1');
    await load(tester, pages[0], 500);
    expect((top(tester, 'b#1') - before).abs(), lessThan(60));
    await tester.pumpAndSettle();
  });

  testWidgets('avanza página a página con alturas muy distintas', (
    tester,
  ) async {
    final pages = chapter('b', 12);
    await show(tester, pages);
    for (var i = 0; i < pages.length; i++) {
      await load(tester, pages[i], i.isEven ? 60 : 700);
    }
    reported.clear();
    for (var i = 0; i < 160; i++) {
      await tester.drag(find.byKey(key), const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    for (var i = 1; i < reported.length; i++) {
      expect(reported[i] - reported[i - 1], inInclusiveRange(0, 1));
    }
    expect(reported.last, 11);

    // Al volver, las páginas recicladas conservan su altura.
    reported.clear();
    for (var i = 0; i < 160; i++) {
      await tester.drag(find.byKey(key), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    for (var i = 1; i < reported.length; i++) {
      expect(reported[i] - reported[i - 1], inInclusiveRange(-1, 0));
    }
    expect(reported.last, 0);
  });

  testWidgets('saltar a un capítulo lo coloca arriba', (tester) async {
    await show(tester, [...chapter('a', 20), ...chapter('b', 20)]);
    key.currentState!.jumpToPage(20);
    await tester.pump();
    expect(top(tester, 'b#0'), 0);
  });
}

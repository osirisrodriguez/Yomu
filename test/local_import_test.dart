import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yomu/data/repositories/local_library_store.dart';
import 'package:yomu/data/sources/local_import_host.dart';

class _Host extends LocalImportHost {
  _Host(this.path);
  final String path;

  @override
  Future<LocalImportSelection?> pickFolder() async => LocalImportSelection(
    path: path,
    name: 'Mi manga',
    fileCount: 2,
    bytes: 0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('importa CBZ y conserva el índice al recargar', () async {
    final root = await Directory.systemTemp.createTemp('yomu_test');
    addTearDown(() => root.delete(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => p.join(root.path, 'support'),
        );

    final folder = await Directory(p.join(root.path, 'manga')).create();
    for (final number in [2, 10, 1]) {
      final archive = Archive();
      for (final name in ['10.jpg', '2.jpg', 'notas.txt']) {
        archive.addFile(ArchiveFile(name, 3, [1, 2, 3]));
      }
      await File(p.join(folder.path, 'Capítulo $number.cbz'))
          .writeAsBytes(ZipEncoder().encode(archive)!);
    }

    final summary = await LocalLibraryStore(_Host(folder.path)).importFolder();
    expect((summary.imported, summary.chapters, summary.pages), (1, 3, 6));

    final reloaded = await LocalLibraryStore(_Host(folder.path)).records();
    expect(reloaded.single.chapters.map((chapter) => chapter.number), [
      '1',
      '2',
      '10',
    ]);
    final page = File.fromUri(Uri.parse(reloaded.single.chapters[0].pages[0]));
    expect(await page.exists(), isTrue);
  });
}

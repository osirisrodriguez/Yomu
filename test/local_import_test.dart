import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yomu/data/repositories/local_library_store.dart';
import 'package:yomu/data/sources/local_import_host.dart';

class _Host extends LocalImportHost {
  _Host(this.path, {this.name = 'Mi manga'});
  final String path;
  final String name;

  @override
  Future<LocalImportSelection?> pickFolder() async =>
      LocalImportSelection(path: path, name: name, fileCount: 2, bytes: 0);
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

  test('separa por manga los capítulos sueltos de Telegram', () async {
    final root = await Directory.systemTemp.createTemp('yomu_test');
    addTearDown(() => root.delete(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => p.join(root.path, 'support'),
        );

    // Cada PDF llega convertido en una carpeta de imágenes con su nombre.
    Future<Directory> folder(String parent, List<String> chapters) async {
      final directory = Directory(p.join(root.path, parent));
      for (final chapter in chapters) {
        final target = Directory(p.join(directory.path, chapter));
        await target.create(recursive: true);
        await File(p.join(target.path, '00000.jpg')).writeAsBytes([1]);
      }
      return directory;
    }

    Future<Map<String, List<String?>>> import(
      Directory directory,
      String name,
    ) async {
      final store = LocalLibraryStore(_Host(directory.path, name: name));
      final before = (await store.records()).length;
      await store.importFolder();
      final records = (await store.records()).skip(before);
      for (final record in records) {
        for (final chapter in record.chapters) {
          final page = File.fromUri(Uri.parse(chapter.pages.single));
          expect(await page.exists(), isTrue);
        }
      }
      return {
        for (final record in records)
          record.manga.title: [
            for (final chapter in record.chapters) chapter.number,
          ],
      };
    }

    final telegram = await folder('t', [
      'Naruto Cap 10',
      'Naruto Cap 9 [Fansub]',
      'One Piece 1101',
      'Uzumaki',
    ]);
    expect(await import(telegram, 'Telegram'), {
      'Naruto': ['9', '10'],
      'One Piece': ['1101'],
      'Uzumaki': [null],
    });

    final single = await folder('s', ['Bleach 1', 'Bleach 2']);
    expect(await import(single, 'Telegram'), {
      'Bleach': ['1', '2'],
    });

    final organized = await folder('o', ['Capitulo 01', '02', 'Extra']);
    final result = await import(organized, 'Berserk');
    expect(result.keys, ['Berserk']);
    expect(result['Berserk'], hasLength(3));
  });
}

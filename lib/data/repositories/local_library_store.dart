import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/api_exception.dart';
import '../../core/utils/chapter_file_name.dart';
import '../models/local_manga.dart';
import '../models/manga.dart';
import '../sources/local_import_host.dart';

class LocalImportSummary {
  const LocalImportSummary({
    this.cancelled = false,
    this.imported = 0,
    this.chapters = 0,
    this.pages = 0,
    this.bytes = 0,
    this.skipped = const [],
  });

  final bool cancelled;
  final int imported;
  final int chapters;
  final int pages;
  final int bytes;

  /// Archivos PDF que no se pudieron abrir.
  final List<String> skipped;
}

const Set<String> _imageExtensions = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.bmp',
  '.wbmp',
  '.jfif',
};

String _fileUri(String path) => Uri.file(path).toString();

String _sanitize(String value) {
  final cleaned = value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  return cleaned.isEmpty ? 'imagen' : cleaned;
}

/// Descomprime fuera del hilo de la interfaz para no congelarla.
Future<List<String>> _extractInBackground(String archive, String target) =>
    Isolate.run(() => _extractArchive(archive, target));

Future<List<String>> _extractArchive(
  String archivePath,
  String targetPath,
) async {
  final target = Directory(targetPath);
  final pages = <String>[];
  final input = InputFileStream(archivePath);
  try {
    final decoded = ZipDecoder().decodeBuffer(input);
    var index = 0;
    for (final file in decoded.files) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      final extension = p.extension(name).toLowerCase();
      if (!_imageExtensions.contains(extension)) continue;
      if (!await target.exists()) {
        await target.create(recursive: true);
      }
      final output = File(
        p.join(
          target.path,
          '${index.toString().padLeft(4, '0')}_${_sanitize(p.basename(name))}',
        ),
      );
      final content = file.content;
      if (content is List<int>) {
        await output.writeAsBytes(content);
        pages.add(_fileUri(output.path));
        index += 1;
      }
    }
  } catch (_) {
    // Un CBZ corrupto se ignora: sus imágenes no se añaden al capítulo.
  } finally {
    await input.close();
  }
  return pages;
}

typedef _MangaRoot = ({Directory directory, String title});

/// Índice persistente de mangas importados y escáner de carpetas/CBZ.
class LocalLibraryStore {
  LocalLibraryStore(this._host);

  static const int _indexVersion = 1;
  static const Set<String> _archiveExtensions = {'.cbz', '.zip'};

  /// Carpetas cuyo nombre no sirve como título de un manga. El nombre vacío
  /// corresponde a archivos elegidos uno a uno.
  static const Set<String> _genericFolderNames = {
    '',
    'telegram',
    'telegram documents',
    'telegram files',
    'documents',
    'documentos',
    'download',
    'downloads',
    'descargas',
  };

  final LocalImportHost _host;
  final List<LocalMangaRecord> _items = [];
  bool _loaded = false;
  Future<void>? _loading;
  Future<Directory>? _baseDirectoryFuture;

  List<LocalMangaRecord> get loadedItems => List.unmodifiable(_items);

  LocalMangaRecord? findLoaded(String mangaId) {
    for (final item in _items) {
      if (item.manga.id == mangaId) return item;
    }
    return null;
  }

  Future<LocalMangaRecord?> find(String mangaId) async {
    await ensureLoaded();
    return findLoaded(mangaId);
  }

  Future<LocalMangaRecord?> findByChapter(String chapterId) async {
    await ensureLoaded();
    for (final item in _items) {
      if (item.chapterById(chapterId) != null) return item;
    }
    return null;
  }

  Future<List<LocalMangaRecord>> records() async {
    await ensureLoaded();
    return loadedItems;
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final pending = _loading;
    if (pending != null) {
      await pending;
      return;
    }
    final future = _load();
    _loading = future;
    try {
      await future;
    } finally {
      _loading = null;
    }
  }

  Future<void> reload() async {
    _loaded = false;
    await ensureLoaded();
  }

  Future<LocalImportSummary> importFolder() async =>
      _import(await _host.pickFolder());

  Future<LocalImportSummary> importFiles() async =>
      _import(await _host.pickFiles());

  Future<LocalImportSummary> _import(LocalImportSelection? selection) async {
    if (selection == null) return const LocalImportSummary(cancelled: true);

    var records = <LocalMangaRecord>[];
    try {
      records = await _scanSelection(selection);
      if (records.isEmpty) {
        throw ApiException(
          selection.skipped.isEmpty
              ? 'No se encontraron archivos PDF, CBZ ni imágenes.'
              : 'No se pudieron abrir los PDF: están dañados o tienen '
                    'contraseña.',
        );
      }
      await ensureLoaded();
      _items.addAll(records);
      await _save();
    } catch (_) {
      final importedIds = records.map((record) => record.manga.id).toSet();
      if (importedIds.isNotEmpty) {
        _items.removeWhere((item) => importedIds.contains(item.manga.id));
      }
      await _deleteDirectory(selection.path);
      rethrow;
    }

    var chapters = 0;
    var pages = 0;
    var bytes = 0;
    for (final record in records) {
      chapters += record.chapters.length;
      for (final chapter in record.chapters) {
        pages += chapter.pages.length;
      }
      bytes += record.sizeBytes;
    }
    return LocalImportSummary(
      imported: records.length,
      chapters: chapters,
      pages: pages,
      bytes: bytes,
      skipped: selection.skipped,
    );
  }

  Future<void> delete(LocalMangaRecord record) async {
    await ensureLoaded();
    _items.removeWhere((item) => item.manga.id == record.manga.id);
    await _save();
    await _deleteDirectory(record.directory);
  }

  Future<Directory> _baseDirectory() {
    return _baseDirectoryFuture ??= () async {
      final support = await getApplicationSupportDirectory();
      final directory = Directory(p.join(support.path, 'local_library'));
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      return directory;
    }();
  }

  Future<File> _indexFile() async {
    final directory = await _baseDirectory();
    return File(p.join(directory.path, 'index.json'));
  }

  Future<void> _load() async {
    _items.clear();
    final file = await _indexFile();
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          if ((decoded['version'] as num?)?.toInt() != _indexVersion) {
            // Compatibilidad: se intenta leer igualmente la lista de items.
          }
          for (final item in decoded['items'] as List? ?? const []) {
            if (item is Map) {
              try {
                _items.add(
                  LocalMangaRecord.fromJson(item.cast<String, dynamic>()),
                );
              } catch (_) {
                // Entrada corrupta: se omite.
              }
            }
          }
        }
      } catch (_) {
        // Índice ilegible: se empieza de cero.
      }
    }
    _loaded = true;
  }

  Future<void> _save() async {
    final file = await _indexFile();
    final data = {
      'version': _indexVersion,
      'items': _items.map((item) => item.toJson()).toList(),
    };
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(data), flush: true);
    // `rename` sustituye el índice de forma atómica: borrarlo antes dejaría la
    // biblioteca vacía si la app se cierra justo en ese momento.
    await temporary.rename(file.path);
  }

  Future<List<LocalMangaRecord>> _scanSelection(
    LocalImportSelection selection,
  ) async {
    final root = Directory(selection.path);
    if (!await root.exists()) {
      throw ApiException('No se pudo acceder a la carpeta importada.');
    }

    final grouped = await _groupBySeries(root, selection.name);
    if (grouped != null) return _buildAll(grouped);

    final directContent = await _hasDirectContent(root);
    final childMangas = <Directory>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      if (await _hasContent(entity)) childMangas.add(entity);
    }

    final mangaRoots = <Directory>[];
    if (directContent) {
      mangaRoots.add(root);
    } else if (childMangas.isEmpty) {
      if (await _hasContent(root)) mangaRoots.add(root);
    } else if (childMangas.length == 1) {
      final only = childMangas.first;
      final chapterLike = _looksLikeChapterName(p.basename(only.path));
      final hasChapterChildren = await _hasChapterLikeDescendant(only);
      if (chapterLike || !hasChapterChildren) {
        mangaRoots.add(root);
      } else {
        mangaRoots.add(only);
      }
    } else {
      final chapterLikeChildren = childMangas
          .where((child) => _looksLikeChapterName(p.basename(child.path)))
          .length;
      if (chapterLikeChildren == childMangas.length ||
          chapterLikeChildren * 2 >= childMangas.length) {
        mangaRoots.add(root);
      } else {
        mangaRoots.addAll(childMangas);
      }
    }

    return _buildAll([
      for (final directory in mangaRoots)
        (
          directory: directory,
          title: p.equals(directory.path, root.path)
              ? selection.name
              : p.basename(directory.path),
        ),
    ]);
  }

  Future<List<LocalMangaRecord>> _buildAll(List<_MangaRoot> roots) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final records = <LocalMangaRecord>[];
    for (var index = 0; index < roots.length; index++) {
      final record = await _buildManga(
        roots[index].directory,
        mangaId: 'local:$stamp:$index',
        title: roots[index].title.trim(),
      );
      if (record != null) records.add(record);
    }
    return records;
  }

  /// Separa por obra los capítulos sueltos de una carpeta de descargas, como
  /// la de Telegram, según el nombre de cada archivo.
  ///
  /// Devuelve `null` si la carpeta ya está organizada por capítulos.
  Future<List<_MangaRoot>?> _groupBySeries(Directory root, String name) async {
    final units = <FileSystemEntity>[];
    final others = <Directory>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is File) {
        if (_archiveExtensions.contains(
          p.extension(entity.path).toLowerCase(),
        )) {
          units.add(entity);
        }
      } else if (entity is Directory && await _hasContent(entity)) {
        final nested = await entity
            .list(followLinks: false)
            .any((child) => child is Directory);
        final onlyImages = !nested && (await _imagesIn(entity)).isNotEmpty;
        (onlyImages ? units : others).add(entity);
      }
    }
    if (units.isEmpty ||
        others.any((item) => _looksLikeChapterName(p.basename(item.path)))) {
      return null;
    }

    final groups = <String, List<FileSystemEntity>>{};
    final titles = <String, String>{};
    for (final unit in units) {
      final parsed = ChapterFileName.parse(
        unit is File
            ? p.basenameWithoutExtension(unit.path)
            : p.basename(unit.path),
      );
      groups.putIfAbsent(parsed.seriesKey, () => []).add(unit);
      titles.putIfAbsent(parsed.seriesKey, () => parsed.series);
    }
    final unnamed = groups['']?.length ?? 0;
    if (unnamed > 0 && unnamed * 2 >= units.length) return null;

    final generic = _genericFolderNames.contains(name.trim().toLowerCase());
    if (groups.length == 1 && others.isEmpty) {
      return [(directory: root, title: generic ? titles.values.first : name)];
    }

    final roots = <_MangaRoot>[];
    for (final entry in groups.entries) {
      final target = await Directory(
        p.join(root.path, '__yomu_series_${roots.length}'),
      ).create();
      for (final unit in entry.value) {
        await unit.rename(p.join(target.path, p.basename(unit.path)));
      }
      roots.add((
        directory: target,
        title: entry.key.isEmpty ? name : titles[entry.key]!,
      ));
    }
    for (final directory in others) {
      roots.add((directory: directory, title: p.basename(directory.path)));
    }
    roots.sort((a, b) => _naturalCompare(a.title, b.title));
    return roots;
  }

  Future<LocalMangaRecord?> _buildManga(
    Directory root, {
    required String mangaId,
    required String title,
  }) async {
    final chapters = <LocalChapterRecord>[];
    final extractedDirectories = <String>[];

    final archiveFiles = await _filesUnder(root, _archiveExtensions);
    archiveFiles.sort(
      (a, b) => _naturalCompare(
        p.relative(a.path, from: root.path),
        p.relative(b.path, from: root.path),
      ),
    );
    for (final archive in archiveFiles) {
      final target = Directory(
        p.join(
          archive.parent.path,
          '${p.basenameWithoutExtension(archive.path)}__yomu_pages',
        ),
      );
      if (await target.exists()) {
        await _deleteDirectory(target.path);
      }
      final pages = await _extractInBackground(archive.path, target.path);
      if (pages.isEmpty) {
        await _deleteDirectory(target.path);
        continue;
      }
      extractedDirectories.add(target.path);
      final relative = p.withoutExtension(
        p.relative(archive.path, from: root.path),
      );
      chapters.add(
        LocalChapterRecord(
          id: '$mangaId:ch:${chapters.length}',
          title: _titleForPath(relative),
          number: _chapterNumber(relative),
          pages: pages,
        ),
      );
      // El CBZ ya está extraído; se elimina para no duplicar el espacio.
      try {
        await archive.delete();
      } catch (_) {
        // Si no se puede borrar, se conserva sin afectar la lectura.
      }
    }

    final imageDirectories = <Directory>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! Directory) continue;
      if (_isInsideAny(entity.path, extractedDirectories)) continue;
      if ((await _imagesIn(entity)).isNotEmpty) {
        imageDirectories.add(entity);
      }
    }

    final nonRoot =
        imageDirectories
            .where((directory) => !p.equals(directory.path, root.path))
            .toList()
          ..sort((a, b) => a.path.length.compareTo(b.path.length));

    final selectedDirectories = <Directory>[];
    final selectedPaths = <String>{};
    for (final directory in nonRoot) {
      final hasSelectedAncestor = selectedPaths.any(
        (parent) => p.isWithin(parent, directory.path),
      );
      if (hasSelectedAncestor) continue;
      selectedDirectories.add(directory);
      selectedPaths.add(directory.path);
    }

    if (selectedDirectories.isEmpty && chapters.isEmpty) {
      final rootImages = await _imagesIn(root);
      if (rootImages.isNotEmpty) {
        chapters.add(
          LocalChapterRecord(
            id: '$mangaId:ch:${chapters.length}',
            title: 'Capítulo único',
            pages: rootImages.map((file) => _fileUri(file.path)).toList(),
          ),
        );
      }
    } else {
      for (final directory in selectedDirectories) {
        final images = await _imagesIn(directory);
        if (images.isEmpty) continue;
        final relative = p.relative(directory.path, from: root.path);
        chapters.add(
          LocalChapterRecord(
            id: '$mangaId:ch:${chapters.length}',
            title: _titleForPath(relative),
            number: _chapterNumber(relative),
            pages: images.map((file) => _fileUri(file.path)).toList(),
          ),
        );
      }
    }

    if (chapters.isEmpty) return null;
    chapters.sort((a, b) => _naturalCompare(a.title, b.title));

    // Los IDs se regeneran tras ordenar para que el orden del lector coincida.
    final orderedChapters = <LocalChapterRecord>[];
    for (var index = 0; index < chapters.length; index++) {
      final chapter = chapters[index];
      orderedChapters.add(
        LocalChapterRecord(
          id: '$mangaId:ch:$index',
          title: chapter.title,
          number: chapter.number,
          pages: chapter.pages,
        ),
      );
    }

    final cover = orderedChapters.first.pages.first;
    final sizeBytes = await _sizeOfChapters(orderedChapters);
    final manga = Manga(
      id: mangaId,
      title: title.isEmpty ? 'Manga importado' : title,
      description: 'Manga importado desde el almacenamiento del dispositivo.',
      contentRating: 'safe',
      sourceId: 'local',
      coverUrl: cover,
    );

    return LocalMangaRecord(
      manga: manga,
      directory: root.path,
      chapters: orderedChapters,
      importedAt: DateTime.now(),
      sizeBytes: sizeBytes,
    );
  }

  Future<List<File>> _filesUnder(Directory root, Set<String> extensions) async {
    final files = <File>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      if (extensions.contains(p.extension(entity.path).toLowerCase())) {
        files.add(entity);
      }
    }
    return files;
  }

  Future<List<File>> _imagesIn(Directory directory) async {
    final images = <File>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File &&
          _imageExtensions.contains(p.extension(entity.path).toLowerCase())) {
        images.add(entity);
      }
    }
    images.sort(
      (a, b) => _naturalCompare(p.basename(a.path), p.basename(b.path)),
    );
    return images;
  }

  Future<bool> _hasDirectContent(Directory directory) async {
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final extension = p.extension(entity.path).toLowerCase();
      if (_imageExtensions.contains(extension) ||
          _archiveExtensions.contains(extension)) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _hasContent(Directory directory) async {
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final extension = p.extension(entity.path).toLowerCase();
      if (_imageExtensions.contains(extension) ||
          _archiveExtensions.contains(extension)) {
        return true;
      }
    }
    return false;
  }

  bool _looksLikeChapterName(String name) {
    final text = name.toLowerCase().trim();
    if (RegExp(r'^\d+([\s._-]|$)').hasMatch(text)) return true;
    return RegExp(
      r'^(ch|chap|chapter|cap|capitulo|capítulo|vol|volume|tomo|ep|episodio|episode|extra|omake|oneshot)([\s._-]|$)',
    ).hasMatch(text);
  }

  Future<bool> _hasChapterLikeDescendant(Directory directory) async {
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is Directory) {
        if (_looksLikeChapterName(p.basename(entity.path))) return true;
        if (await _hasChapterLikeDescendant(entity)) return true;
      } else if (entity is File &&
          _archiveExtensions.contains(p.extension(entity.path).toLowerCase()) &&
          _looksLikeChapterName(p.basenameWithoutExtension(entity.path))) {
        return true;
      }
    }
    return false;
  }

  Future<int> _sizeOfChapters(List<LocalChapterRecord> chapters) async {
    var total = 0;
    for (final chapter in chapters) {
      for (final page in chapter.pages) {
        try {
          final file = File.fromUri(Uri.parse(page));
          if (await file.exists()) total += await file.length();
        } catch (_) {
          // Ignorar rutas no resolubles.
        }
      }
    }
    return total;
  }

  Future<void> _deleteDirectory(String path) async {
    if (path.isEmpty) return;
    try {
      final directory = Directory(path);
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // El borrado es best-effort.
    }
  }

  bool _isInsideAny(String path, List<String> parents) {
    for (final parent in parents) {
      if (p.equals(path, parent) || p.isWithin(parent, path)) return true;
    }
    return false;
  }

  String _titleForPath(String relative) {
    if (relative.trim().isEmpty) return 'Capítulo único';
    final parts = p.split(relative).where((part) => part.trim().isNotEmpty);
    final joined = parts.join(' · ').trim();
    return joined.isEmpty ? 'Capítulo único' : joined;
  }

  String? _chapterNumber(String relative) =>
      ChapterFileName.parse(p.basename(relative)).number;

  int _naturalCompare(String a, String b) {
    final left = _chunks(a.toLowerCase());
    final right = _chunks(b.toLowerCase());
    final length = left.length < right.length ? left.length : right.length;
    for (var index = 0; index < length; index++) {
      final leftChunk = left[index];
      final rightChunk = right[index];
      final leftNumber = int.tryParse(leftChunk);
      final rightNumber = int.tryParse(rightChunk);
      if (leftNumber != null && rightNumber != null) {
        final compared = leftNumber.compareTo(rightNumber);
        if (compared != 0) return compared;
      } else {
        final compared = leftChunk.compareTo(rightChunk);
        if (compared != 0) return compared;
      }
    }
    return left.length.compareTo(right.length);
  }

  List<String> _chunks(String value) {
    return RegExp(r'\d+|\D+')
        .allMatches(value)
        .map((match) => match.group(0) ?? '')
        .toList(growable: false);
  }
}

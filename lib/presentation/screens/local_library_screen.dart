import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/api_exception.dart';
import '../../data/models/local_manga.dart';
import '../../data/repositories/local_library_store.dart';
import '../providers/app_providers.dart';
import '../providers/local_library_provider.dart';
import '../widgets/cover_image.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class LocalLibraryScreen extends ConsumerStatefulWidget {
  const LocalLibraryScreen({super.key});

  @override
  ConsumerState<LocalLibraryScreen> createState() => _LocalLibraryScreenState();
}

class _LocalLibraryScreenState extends ConsumerState<LocalLibraryScreen> {
  bool _importing = false;

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(localLibraryProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: const Text('Leer sin internet'),
        actions: [
          GlassIconButton(
            tooltip: 'Importar carpeta',
            onPressed: _importing ? null : _importFolder,
            icon: Icons.create_new_folder_outlined,
            color: _importing ? Colors.white38 : Colors.white,
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: value.when(
        loading: () => const AppLoadingView(message: 'Cargando tus mangas…'),
        error: (error, _) => AppErrorView(
          error: error,
          onRetry: () => ref.read(localLibraryProvider.notifier).load(),
        ),
        data: (items) => _buildList(items),
      ),
    );
  }

  Widget _buildList(List<LocalMangaRecord> items) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 128),
      children: [
        _ImportCard(
          importing: _importing,
          onFolder: _importFolder,
          onFiles: _importFiles,
        ),
        if (_importing) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(minHeight: 3),
        ],
        const SizedBox(height: 12),
        const _OfflineModeSwitch(),
        const SizedBox(height: 18),
        if (items.isEmpty)
          const AppEmptyView(
            icon: Icons.folder_open_outlined,
            title: 'Sin mangas importados',
            message:
                'Elige una carpeta, como la de Telegram, o sólo los archivos '
                'PDF o CBZ que quieras leer.',
          )
        else
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _LocalMangaTile(
                record: item,
                onTap: () => context.push(
                  '/manga/${Uri.encodeComponent(item.manga.id)}',
                ),
                onDelete: () => _confirmDelete(item),
              ),
            ),
      ],
    );
  }

  Future<void> _importFolder() =>
      _import(ref.read(localLibraryProvider.notifier).importFolder);

  Future<void> _importFiles() =>
      _import(ref.read(localLibraryProvider.notifier).importFiles);

  Future<void> _import(Future<LocalImportSummary> Function() run) async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final summary = await run();
      if (!mounted || summary.cancelled) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_summaryText(summary))));
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo completar la importación.')),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _confirmDelete(LocalMangaRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar manga importado'),
        content: Text(
          'Se borrarán las imágenes de "${record.manga.title}" del '
          'almacenamiento de la app. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(localLibraryProvider.notifier).remove(record);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Manga importado eliminado.')));
  }
}

class _OfflineModeSwitch extends ConsumerWidget {
  const _OfflineModeSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      blurSigma: 0,
      child: SwitchListTile(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
        title: const Text('Modo sin internet'),
        subtitle: const Text(
          'Muestra sólo tus mangas importados. Se activa solo cuando no hay '
          'conexión.',
        ),
        value: ref.watch(settingsProvider.select((item) => item.offlineMode)),
        onChanged: ref.read(settingsProvider.notifier).setOfflineMode,
      ),
    );
  }
}

class _ImportCard extends StatelessWidget {
  const _ImportCard({
    required this.importing,
    required this.onFolder,
    required this.onFiles,
  });

  final bool importing;
  final VoidCallback onFolder;
  final VoidCallback onFiles;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      blurSigma: 12,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.folder_copy_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Importar mangas del dispositivo',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Se guardan en la app para leerlos sin conexión. '
            'Elige una carpeta completa o sólo algunos archivos PDF, CBZ o '
            'ZIP. Los capítulos sueltos se agrupan por el nombre del archivo, '
            'por ejemplo "Naruto Cap 12.pdf". Si ya tienes ese manga, se '
            'agregan sólo los capítulos que falten. Los PDF largos pueden tardar '
            'unos minutos.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: importing ? null : onFolder,
              icon: importing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.folder_open_outlined),
              label: Text(importing ? 'Importando…' : 'Elegir carpeta'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: importing ? null : onFiles,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Elegir archivos'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocalMangaTile extends StatelessWidget {
  const _LocalMangaTile({
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  final LocalMangaRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(22)),
      blurSigma: 0,
      child: ListTile(
        onTap: onTap,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(22)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: CoverImage(
          url: record.manga.coverUrl256,
          width: 52,
          height: 74,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        title: Text(
          record.manga.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${record.chapters.length} capítulo(s) · '
          '${_formatBytes(record.sizeBytes)}',
        ),
        trailing: IconButton(
          tooltip: 'Eliminar del almacenamiento',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline),
        ),
      ),
    );
  }
}

String _summaryText(LocalImportSummary summary) {
  final duplicates = summary.duplicates;
  final skipped = summary.skipped.length;
  return [
    if (summary.chapters == 0)
      'No hay capítulos nuevos.'
    else ...[
      if (summary.imported > 0) 'Mangas nuevos: ${summary.imported}.',
      if (summary.updated > 0) 'Mangas actualizados: ${summary.updated}.',
      'Se agregaron ${summary.chapters} capítulo(s) y '
          '${summary.pages} página(s) (${_formatBytes(summary.bytes)}).',
    ],
    if (duplicates > 0) 'Ya tenías $duplicates capítulo(s).',
    if (skipped > 0) 'No se pudieron abrir $skipped PDF.',
  ].join(' ');
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 MB';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  if (unit == 0) return '${value.toStringAsFixed(0)} ${units[unit]}';
  return '${value.toStringAsFixed(1)} ${units[unit]}';
}

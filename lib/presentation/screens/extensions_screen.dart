import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/api_exception.dart';
import '../../data/models/mihon_extension.dart';
import '../../data/models/mihon_repository.dart';
import '../providers/app_providers.dart';
import '../providers/explore_controller.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class ExtensionsScreen extends ConsumerStatefulWidget {
  const ExtensionsScreen({super.key});

  @override
  ConsumerState<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends ConsumerState<ExtensionsScreen> {
  bool _busy = false;
  bool _showRepository = true;
  String? _installingPkg;
  String _query = '';
  String _language = 'all';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _install() async {
    if (_busy || _installingPkg != null) return;
    setState(() => _busy = true);
    try {
      final installed = await ref.read(mihonHostProvider).installExtension();
      _refreshAfterExtensionChange();
      if (!mounted) return;
      if (installed.isEmpty) {
        _showMessage('No se instaló ninguna extensión.');
      } else {
        final names = installed.map((extension) => extension.name).join(', ');
        _showMessage('Extensión instalada: $names');
      }
    } catch (error) {
      if (mounted) _showMessage(friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _installFromRepository(
    MihonRepositoryExtension extension,
  ) async {
    if (_busy || _installingPkg != null) return;
    setState(() => _installingPkg = extension.pkgName);
    try {
      final installed = await ref
          .read(mihonHostProvider)
          .installExtensionFromUrl(extension.apkUrl);
      _refreshAfterExtensionChange();
      if (!mounted) return;
      if (installed.isEmpty) {
        _showMessage('No se pudo instalar la extensión.');
      } else {
        final names = installed.map((item) => item.name).join(', ');
        _showMessage('Extensión instalada: $names');
      }
    } catch (error) {
      if (mounted) _showMessage(friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _installingPkg = null);
    }
  }

  Future<void> _export() async {
    if (_busy || _installingPkg != null) return;
    setState(() => _busy = true);
    try {
      final copied = await ref.read(mihonHostProvider).exportExtensions();
      if (!mounted) return;
      if (copied < 0) {
        _showMessage('Exportación cancelada.');
      } else if (copied == 0) {
        _showMessage('No hay APK de extensiones para exportar.');
      } else {
        _showMessage('Se copiaron $copied APK(s) a la carpeta elegida.');
      }
    } catch (error) {
      if (mounted) _showMessage(friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(MihonExtension extension) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar extensión'),
        content: Text(
          'Se eliminará "${extension.name}". Los mangas guardados en la '
          'biblioteca se conservarán, pero no podrás leerlos hasta volver a '
          'instalarla.',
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
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(mihonHostProvider).removeExtension(extension.pkgName);
      _refreshAfterExtensionChange();
      if (mounted) _showMessage('Extensión eliminada.');
    } catch (error) {
      if (mounted) _showMessage(friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Refresco global tras instalar o eliminar una extensión: recarga la lista
  /// de extensiones y recrea los controladores de Explorar para que, al
  /// volver a esa pantalla, se elija una fuente válida y se carguen los
  /// mangas respetando todos los filtros y ajustes del usuario.
  void _refreshAfterExtensionChange() {
    ref.invalidate(mihonExtensionsProvider);
    ref.invalidate(exploreControllerProvider);
    ref.invalidate(adultExploreControllerProvider);
  }

  List<Widget> _appBarActions() {
    if (_busy || _installingPkg != null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 18),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        SizedBox(width: 10),
      ];
    }
    if (_showRepository) {
      return [
        GlassIconButton(
          tooltip: 'Actualizar repositorio',
          onPressed: () => ref.invalidate(mihonRepositoryProvider),
          icon: Icons.refresh,
        ),
        const SizedBox(width: 10),
      ];
    }
    return [
      GlassIconButton(
        tooltip: 'Instalar desde Descargas',
        onPressed: _install,
        icon: Icons.add,
      ),
      GlassIconButton(
        tooltip: 'Exportar APKs instalados',
        onPressed: _export,
        icon: Icons.save_alt,
      ),
      const SizedBox(width: 10),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final extensionsValue = ref.watch(mihonExtensionsProvider);
    final repositoryValue = ref.watch(mihonRepositoryProvider);
    final allowAdult = ref.watch(settingsProvider).ageConfirmed;
    final installed = extensionsValue.valueOrNull ?? const <MihonExtension>[];

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: const Text('Extensiones'),
        actions: _appBarActions(),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('Repositorio'),
                  icon: Icon(Icons.cloud_download_outlined),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('Instaladas'),
                  icon: Icon(Icons.extension_outlined),
                ),
              ],
              selected: {_showRepository},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                setState(() => _showRepository = selection.first);
              },
            ),
          ),
          Expanded(
            child: _showRepository
                ? _buildRepository(repositoryValue, installed, allowAdult)
                : _buildInstalled(extensionsValue),
          ),
        ],
      ),
    );
  }

  Widget _buildRepository(
    AsyncValue<List<MihonRepositoryExtension>> value,
    List<MihonExtension> installed,
    bool allowAdult,
  ) {
    return value.when(
      loading: () => const AppLoadingView(
        message: 'Cargando extensiones del repositorio…',
      ),
      error: (error, _) => AppErrorView(
        error: error,
        onRetry: () => ref.invalidate(mihonRepositoryProvider),
      ),
      data: (catalog) {
        final installedByPkg = {
          for (final extension in installed) extension.pkgName: extension,
        };
        final query = _query.trim().toLowerCase();
        final filtered = catalog
            .where((extension) {
              if (!allowAdult && extension.isAdult) return false;
              if (_language == 'es' && !extension.hasSpanish) return false;
              if (_language == 'en' && !extension.hasEnglish) return false;
              return extension.matches(query);
            })
            .toList(growable: false);

        return Column(
          children: [
            _buildRepositoryToolbar(filtered.length, allowAdult),
            Expanded(
              child: filtered.isEmpty
                  ? AppEmptyView(
                      icon: Icons.extension_off_outlined,
                      title: 'Sin extensiones disponibles',
                      message: query.isEmpty
                          ? 'No hay extensiones que coincidan con el filtro.'
                          : 'No se encontraron extensiones para "$query".',
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        ref.invalidate(mihonRepositoryProvider);
                        await ref.read(mihonRepositoryProvider.future);
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 128),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final extension = filtered[index];
                          final installedExtension =
                              installedByPkg[extension.pkgName];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _RepositoryExtensionCard(
                              extension: extension,
                              installed: installedExtension,
                              enabled: !_busy && _installingPkg == null,
                              installing: _installingPkg == extension.pkgName,
                              onInstall: () =>
                                  _installFromRepository(extension),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRepositoryToolbar(int count, bool allowAdult) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar extensión, fuente o idioma…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpiar búsqueda',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close),
                    ),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.06),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Todos'),
                selected: _language == 'all',
                onSelected: (_) => setState(() => _language = 'all'),
              ),
              ChoiceChip(
                label: const Text('Español'),
                selected: _language == 'es',
                onSelected: (_) => setState(() => _language = 'es'),
              ),
              ChoiceChip(
                label: const Text('Inglés'),
                selected: _language == 'en',
                onSelected: (_) => setState(() => _language = 'en'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            allowAdult
                ? '$count extensiones disponibles'
                : '$count extensiones disponibles · +18 ocultas',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildInstalled(AsyncValue<List<MihonExtension>> value) {
    return value.when(
      loading: () => const AppLoadingView(message: 'Cargando extensiones…'),
      error: (error, _) => AppErrorView(
        error: error,
        onRetry: () => ref.invalidate(mihonExtensionsProvider),
      ),
      data: (extensions) {
        if (extensions.isEmpty) {
          return AppEmptyView(
            icon: Icons.extension_outlined,
            title: 'Sin extensiones instaladas',
            message:
                'Busca una extensión en el repositorio y descárgala '
                'directamente desde la app, o instala un APK desde tu '
                'dispositivo.',
            action: FilledButton.icon(
              onPressed: () => setState(() => _showRepository = true),
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Abrir repositorio'),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(mihonExtensionsProvider);
            await ref.read(mihonExtensionsProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 128),
            children: [
              for (final extension in extensions) ...[
                _ExtensionCard(
                  extension: extension,
                  enabled: !_busy && _installingPkg == null,
                  onRemove: () => _remove(extension),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'El botón + instala un APK guardado en tu dispositivo. '
                  'El botón de guardar copia todos los APK instalados a la '
                  'carpeta que elijas. Las extensiones son software de '
                  'terceros: instala sólo APKs de fuentes confiables.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RepositoryExtensionCard extends StatelessWidget {
  const _RepositoryExtensionCard({
    required this.extension,
    required this.installed,
    required this.enabled,
    required this.installing,
    required this.onInstall,
  });

  final MihonRepositoryExtension extension;
  final MihonExtension? installed;
  final bool enabled;
  final bool installing;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final installedVersion = installed?.versionCode;
    final updateAvailable =
        installedVersion != null && extension.versionCode > installedVersion;
    final isInstalled = installedVersion != null && !updateAvailable;

    return GlassSurface(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      blurSigma: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RepositoryIcon(url: extension.iconUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            extension.name,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (extension.isAdult) ...[
                          const SizedBox(width: 8),
                          const _AdultBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${extension.versionLabel} · ${extension.languageLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            extension.sourceSummary,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${extension.sources.length} fuente(s)'
                  '${updateAvailable ? ' · actualización disponible' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: updateAvailable ? theme.colorScheme.primary : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _buildActionButton(updateAvailable, isInstalled),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(bool updateAvailable, bool isInstalled) {
    if (installing) {
      return const FilledButton.tonal(
        onPressed: null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text('Instalando…'),
          ],
        ),
      );
    }
    if (isInstalled) {
      return const OutlinedButton(onPressed: null, child: Text('Instalada'));
    }
    return FilledButton.icon(
      onPressed: enabled ? onInstall : null,
      icon: Icon(
        updateAvailable ? Icons.system_update_alt : Icons.download_outlined,
        size: 18,
      ),
      label: Text(updateAvailable ? 'Actualizar' : 'Instalar'),
    );
  }
}

class _RepositoryIcon extends StatelessWidget {
  const _RepositoryIcon({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final icon = Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: const Icon(Icons.extension_outlined, size: 24),
    );
    if (url.isEmpty) return icon;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: CachedNetworkImage(
        imageUrl: url,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => icon,
        placeholder: (_, _) => icon,
      ),
    );
  }
}

class _AdultBadge extends StatelessWidget {
  const _AdultBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.34)),
      ),
      child: const Text(
        '+18',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.redAccent,
        ),
      ),
    );
  }
}

class _ExtensionCard extends StatelessWidget {
  const _ExtensionCard({
    required this.extension,
    required this.enabled,
    required this.onRemove,
  });

  final MihonExtension extension;
  final bool enabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final version = extension.versionName.isEmpty
        ? 'v${extension.versionCode}'
        : 'v${extension.versionName}';

    return GlassSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      blurSigma: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                extension.isBroken
                    ? Icons.error_outline
                    : Icons.extension_outlined,
                color: extension.isBroken
                    ? Colors.orangeAccent
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(extension.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      '$version · ${extension.pkgName}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Eliminar',
                onPressed: enabled ? onRemove : null,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          if (extension.error != null) ...[
            const SizedBox(height: 8),
            Text(
              extension.error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.orangeAccent,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final source in extension.sources)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      isAdultOnlyMihonSource(extension, source)
                          ? Icons.visibility_outlined
                          : Icons.public,
                      size: 15,
                    ),
                    label: Text(
                      isAdultOnlyMihonSource(extension, source)
                          ? '${source.name} · ${source.languageLabel} · +18'
                          : '${source.name} · ${source.languageLabel}',
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

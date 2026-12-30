import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/user_settings.dart';
import '../providers/app_providers.dart';
import '../providers/local_library_provider.dart';
import '../widgets/liquid_glass.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const Map<MetadataSource, String> _metadataLabels = {
    MetadataSource.all: 'Todas (recomendado)',
    MetadataSource.anilist: 'AniList',
    MetadataSource.jikan: 'MyAnimeList (Jikan)',
    MetadataSource.mangaupdates: 'MangaUpdates',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final installedExtensions =
        ref.watch(mihonExtensionsProvider).valueOrNull?.length ?? 0;
    final importedMangas =
        ref.watch(localLibraryProvider).valueOrNull?.length ?? 0;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const GlassAppBar(title: Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 128),
        children: [
          _SettingsSection(
            title: 'Lectura',
            children: [
              ListTile(
                title: const Text('Idioma de capítulos'),
                subtitle: const Text(
                  'Idioma preferido para los capítulos de tus extensiones.',
                ),
                trailing: Text(
                  AppConstants.chapterLanguageLabels[settings
                          .chapterLanguage] ??
                      settings.chapterLanguage.toUpperCase(),
                ),
                onTap: () async {
                  final value = await _pickOption<String>(
                    context,
                    title: 'Idioma de capítulos',
                    options: AppConstants.chapterLanguageLabels,
                    selected: settings.chapterLanguage,
                  );
                  if (value != null) controller.setChapterLanguage(value);
                },
              ),
              SwitchListTile(
                title: const Text('Ahorro de datos'),
                subtitle: const Text(
                  'Solicita imágenes de menor calidad cuando la extensión lo '
                  'permite.',
                ),
                value: settings.dataSaver,
                onChanged: controller.setDataSaver,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Modo de lectura por defecto'),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ReadingMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ReadingMode.vertical,
                            icon: Icon(Icons.view_agenda_outlined),
                            label: Text('Vertical'),
                          ),
                          ButtonSegment(
                            value: ReadingMode.horizontal,
                            icon: Icon(Icons.view_carousel_outlined),
                            label: Text('Horizontal'),
                          ),
                        ],
                        selected: {settings.readingMode},
                        onSelectionChanged: (selection) {
                          controller.setReadingMode(selection.first);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                title: const Text('Capítulos en orden ascendente'),
                subtitle: const Text(
                  'Muestra primero los capítulos con el número menor.',
                ),
                value: settings.chaptersAscending,
                onChanged: controller.setChaptersAscending,
              ),
              SwitchListTile(
                title: const Text('Continuar al siguiente capítulo'),
                subtitle: const Text(
                  'Al llegar al final del capítulo abre el siguiente '
                  'automáticamente. Si es el último, el manga pasa a Vistos.',
                ),
                value: settings.autoNextChapter,
                onChanged: controller.setAutoNextChapter,
              ),
            ],
          ),
          _SettingsSection(
            title: 'Clasificación de contenido',
            children: [
              if (!settings.ageConfirmed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.orange.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              color: Colors.orange,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Modo seguro activo',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Sólo se permiten las clasificaciones safe y '
                          'suggestive en la sección general.',
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: () async {
                            await controller.confirmAge();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Mayoría de edad confirmada. Ya puedes '
                                  'activar contenido para adultos.',
                                ),
                              ),
                            );
                          },
                          child: const Text(
                            'Confirmo que soy mayor de 18 años',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('Mayoría de edad confirmada'),
                  subtitle: const Text(
                    'Puedes activar las cuatro clasificaciones de contenido.',
                  ),
                  trailing: TextButton(
                    onPressed: () =>
                        controller.completeAgeGate(confirmed: false),
                    child: const Text('Volver a modo seguro'),
                  ),
                ),
              for (final rating in AppConstants.allContentRatings)
                SwitchListTile(
                  title: Text(
                    AppConstants.contentRatingLabels[rating] ?? rating,
                  ),
                  subtitle: Text(
                    rating == 'safe' || rating == 'suggestive'
                        ? 'Disponible en modo seguro.'
                        : 'Requiere confirmar la mayoría de edad.',
                  ),
                  value: settings.enabledRatings.contains(rating),
                  onChanged:
                      (rating == 'erotica' || rating == 'pornographic') &&
                          !settings.ageConfirmed
                      ? null
                      : (value) => controller.setRating(rating, value),
                ),
              if (settings.ageConfirmed)
                SwitchListTile(
                  title: const Text('Mostrar sección +18'),
                  subtitle: const Text(
                    'Separa las fuentes y los mangas con etiqueta Hentai. '
                    'Haz doble toque en Explorar para abrirla.',
                  ),
                  value: settings.adultSectionUnlocked,
                  onChanged: controller.setAdultSectionUnlocked,
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Text(
                  'La sección general aplica las clasificaciones activadas. '
                  'La sección +18 sólo muestra mangas con la etiqueta Hentai.',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Fuente de metadatos',
            children: [
              ListTile(
                title: const Text('Proveedor preferido'),
                subtitle: const Text(
                  'AniList, Jikan y MangaUpdates se consultan desde los IDs '
                  'del manga. No todas las extensiones incluyen esos enlaces.',
                ),
                trailing: Text(
                  _metadataLabels[settings.metadataSource] ?? 'Todas',
                ),
                onTap: () async {
                  final value = await _pickOption<MetadataSource>(
                    context,
                    title: 'Fuente de metadatos',
                    options: _metadataLabels,
                    selected: settings.metadataSource,
                  );
                  if (value != null) controller.setMetadataSource(value);
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Biblioteca local',
            children: [
              ListTile(
                leading: const Icon(Icons.folder_open_outlined),
                title: const Text('Mangas importados'),
                subtitle: Text(
                  importedMangas == 0
                      ? 'Importa carpetas o archivos CBZ desde el dispositivo.'
                      : '$importedMangas manga(s) en el almacenamiento local.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/local'),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Extensiones',
            children: [
              ListTile(
                leading: const Icon(Icons.extension_outlined),
                title: const Text('Extensiones Mihon'),
                subtitle: Text(
                  installedExtensions == 0
                      ? 'Descarga extensiones del repositorio para añadir fuentes.'
                      : '$installedExtensions instalada'
                            '${installedExtensions == 1 ? '' : 's'} · '
                            'Repositorio, generales y +18.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/extensions'),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Datos',
            children: [
              ListTile(
                leading: const Icon(Icons.cleaning_services_outlined),
                title: const Text('Borrar caché'),
                subtitle: const Text(
                  'Elimina respuestas de API e imágenes descargadas.',
                ),
                onTap: () => _clearCache(context, ref),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Acerca de',
            children: const [
              ListTile(
                leading: Icon(Icons.auto_stories),
                title: Text('Yomu 1.0.0'),
                subtitle: Text(
                  'Lector de manga basado en extensiones Mihon/Tachiyomi. '
                  'Metadatos opcionales de AniList, Jikan y MangaUpdates.',
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'Yomu no aloja contenido. Las fuentes provienen de las '
                  'extensiones que tú instalas; los metadatos complementarios '
                  'son de terceros.',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Borrar caché'),
        content: const Text(
          'Se eliminarán las respuestas guardadas y las imágenes en caché. '
          'Los favoritos, el historial y los ajustes no se tocan.',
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
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(apiCacheProvider).clear();
    await DefaultCacheManager().emptyCache();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Caché borrada correctamente.')),
    );
  }

  Future<T?> _pickOption<T>(
    BuildContext context, {
    required String title,
    required Map<T, String> options,
    required T selected,
  }) {
    return showDialog<T>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(title),
        children: [
          for (final entry in options.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(entry.key),
              child: Row(
                children: [
                  Icon(
                    entry.key == selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(entry.value)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ),
        GlassSurface(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          borderRadius: const BorderRadius.all(Radius.circular(24)),
          blurSigma: 0,
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(24)),
            child: Column(children: children),
          ),
        ),
      ],
    );
  }
}

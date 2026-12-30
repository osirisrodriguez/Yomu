import '../../core/utils/api_exception.dart';
import '../api/anilist_api.dart';
import '../api/jikan_api.dart';
import '../api/mangaupdates_api.dart';
import '../models/manga.dart';
import '../models/metadata.dart';
import '../models/user_settings.dart';

/// Orquesta AniList, Jikan y MangaUpdates sin acoplar la UI a cada API.
class MetadataProvider {
  MetadataProvider({
    required this.anilist,
    required this.jikan,
    required this.mangaUpdates,
  });

  final AniListApi anilist;
  final JikanApi jikan;
  final MangaUpdatesApi mangaUpdates;

  /// Ningún proveedor puede bloquear el detalle más de este tiempo.
  static const Duration _providerTimeout = Duration(seconds: 10);

  /// Cada proveedor falla de forma aislada: si una API cae, el detalle sigue
  /// funcionando con los datos que sí estén disponibles.
  Future<MangaMetadata> enrich(
    Manga manga, {
    required MetadataSource source,
    required bool includeAdult,
  }) async {
    AniListInfo? anilistInfo;
    JikanInfo? jikanInfo;
    MangaUpdatesInfo? mangaUpdatesInfo;
    final errors = <String>[];

    final futures = <Future<void>>[];

    final useAniList =
        source == MetadataSource.all || source == MetadataSource.anilist;
    final useJikan =
        source == MetadataSource.all || source == MetadataSource.jikan;
    final useMangaUpdates =
        source == MetadataSource.all || source == MetadataSource.mangaupdates;

    final anilistId = int.tryParse(manga.anilistId ?? '');
    if (useAniList) {
      futures.add(
        () async {
          try {
            if (anilistId != null) {
              try {
                anilistInfo = await anilist.getManga(
                  anilistId,
                  includeAdult: includeAdult,
                );
              } catch (_) {
                // El enlace puede estar desactualizado: se busca por título.
              }
            }
            anilistInfo ??= await anilist.searchManga(
              manga.title,
              includeAdult: includeAdult,
            );
          } catch (error) {
            errors.add('AniList: ${friendlyErrorMessage(error)}');
          }
        }().timeout(
          _providerTimeout,
          onTimeout: () {
            errors.add('AniList: tiempo de espera agotado.');
          },
        ),
      );
    }

    final malId = int.tryParse(manga.malId ?? '');
    if (useJikan) {
      futures.add(
        () async {
          try {
            var id = malId;
            if (id != null) {
              try {
                jikanInfo = await jikan.getManga(
                  id,
                  includeAdult: includeAdult,
                );
              } catch (_) {
                jikanInfo = null;
              }
            }
            if (jikanInfo == null) {
              id = await jikan.findMangaId(
                manga.title,
                includeAdult: includeAdult,
              );
              if (id == null) return;
              jikanInfo = await jikan.getManga(id, includeAdult: includeAdult);
            }
          } catch (error) {
            errors.add('MyAnimeList: ${friendlyErrorMessage(error)}');
          }
        }().timeout(
          _providerTimeout,
          onTimeout: () {
            errors.add('MyAnimeList: tiempo de espera agotado.');
          },
        ),
      );
    }

    if (useMangaUpdates) {
      futures.add(
        () async {
          try {
            final linkedId = manga.mangaUpdatesId;
            if (linkedId != null && linkedId.isNotEmpty) {
              try {
                mangaUpdatesInfo = await mangaUpdates.getSeries(linkedId);
              } catch (_) {
                mangaUpdatesInfo = null;
              }
            }
            if (mangaUpdatesInfo == null) {
              final id = await mangaUpdates.findSeriesId(manga.title);
              if (id == null || id.isEmpty) return;
              mangaUpdatesInfo = await mangaUpdates.getSeries(id);
            }
          } catch (error) {
            errors.add('MangaUpdates: ${friendlyErrorMessage(error)}');
          }
        }().timeout(
          _providerTimeout,
          onTimeout: () {
            errors.add('MangaUpdates: tiempo de espera agotado.');
          },
        ),
      );
    }

    await Future.wait(futures);

    return MangaMetadata(
      anilist: anilistInfo,
      jikan: jikanInfo,
      mangaupdates: mangaUpdatesInfo,
      errors: List.unmodifiable(errors),
    );
  }
}

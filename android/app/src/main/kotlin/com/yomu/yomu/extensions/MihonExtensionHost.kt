package com.yomu.yomu.extensions

import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.util.Base64
import dalvik.system.PathClassLoader
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.SourceFactory
import eu.kanade.tachiyomi.source.model.Filter
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.TimeUnit

/**
 * Loads Tachiyomi/Mihon extension APKs and exposes their sources to Flutter.
 *
 * Extensions are copied into the app private storage and instantiated with a
 * [PathClassLoader] whose parent is the app class loader. The app bundles the
 * Tachiyomi source API so extension classes resolve their superclasses.
 */
class MihonExtensionHost(private val context: Context) {

    private val directory = File(context.filesDir, "mihon_extensions").apply { mkdirs() }

    /** Los APK sin validar viven aparte para que nunca se listen como instalados. */
    private val staging = File(context.cacheDir, "mihon_staging").apply {
        deleteRecursively()
        mkdirs()
    }

    init {
        // Restos de instalaciones interrumpidas en versiones anteriores.
        directory.listFiles { file ->
            file.name == "incoming.apk" ||
                (file.name.startsWith("extension-") && file.extension == "apk")
        }?.forEach { it.delete() }
        // Una actualización cortada a medias se deshace con su copia.
        directory.listFiles { file -> file.extension == "bak" }?.forEach { backup ->
            val original = File(directory, backup.nameWithoutExtension)
            if (original.exists()) backup.delete() else backup.renameTo(original)
        }
    }

    private val downloadClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(120, TimeUnit.SECONDS)
            .callTimeout(180, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()
    }
    private val lock = Any()
    private val updateLocksGuard = Any()
    private val updateLocks = hashMapOf<String, UpdateLock>()
    private val extensions = linkedMapOf<String, InstalledExtension>()
    private val sourcesById = linkedMapOf<Long, SourceRef>()

    private data class InstalledExtension(
        val pkgName: String,
        val name: String,
        val versionName: String,
        val versionCode: Long,
        val sources: List<Source>,
        val nsfw: Boolean = false,
        val error: String? = null,
    )

    private data class SourceRef(val extension: InstalledExtension, val source: Source)

    fun install(uri: Uri): List<Map<String, Any?>> {
        val incoming = File.createTempFile("extension-", ".apk", staging)
        try {
            context.contentResolver.openInputStream(uri)?.use { input ->
                incoming.outputStream().use { output -> copyLimited(input, output) }
            } ?: throw IllegalArgumentException("No se pudo leer el archivo seleccionado.")
        } catch (error: Throwable) {
            incoming.delete()
            throw error
        }
        return installApk(incoming)
    }

    fun installFromUrl(url: String): List<Map<String, Any?>> {
        require(url.startsWith("https://")) {
            "La URL de la extensión no es válida."
        }
        val incoming = File.createTempFile("extension-", ".apk", staging)
        try {
            val request = Request.Builder()
                .url(url)
                .header("User-Agent", TachiyomiRuntime.userAgent)
                .build()
            downloadClient.newCall(request).execute().use { response ->
                if (!response.isSuccessful) {
                    throw IOException(
                        "No se pudo descargar la extensión (${response.code}).",
                    )
                }
                val body = response.body
                if (body.contentLength() > MAX_APK_BYTES) {
                    throw IOException("La extensión supera el tamaño máximo permitido.")
                }
                body.byteStream().use { input ->
                    incoming.outputStream().use { output ->
                        copyLimited(input, output)
                    }
                }
            }
        } catch (error: Throwable) {
            incoming.delete()
            throw error
        }
        return installApk(incoming)
    }

    /**
     * Valida el APK antes de tocar el instalado: si no carga, o si lo firma otro
     * autor, la extensión que ya funcionaba se conserva intacta.
     */
    private fun installApk(incoming: File): List<Map<String, Any?>> {
        try {
            val packageInfo = archivePackageInfo(incoming.absolutePath)
                ?: throw IllegalArgumentException("El archivo no es un APK válido.")
            val pkgName = packageInfo.packageName
            val candidate = readExtension(incoming, pkgName)
            candidate.error?.let {
                throw IllegalArgumentException("La extensión no se pudo cargar. $it")
            }

            synchronized(lock) {
                val target = File(directory, "$pkgName.apk")
                requireSameSigner(target, incoming)

                val backup = File(directory, "$pkgName.apk.bak")
                backup.delete()
                if (target.exists() && !target.renameTo(backup)) {
                    throw IOException("No se pudo preparar la actualización.")
                }
                val installed = try {
                    if (!incoming.renameTo(target)) incoming.copyTo(target, overwrite = true)
                    readExtension(target, pkgName).also { extension ->
                        extension.error?.let { throw IOException(it) }
                    }
                } catch (error: Throwable) {
                    target.delete()
                    if (backup.exists()) backup.renameTo(target)
                    throw error
                }
                backup.delete()

                removeSourcesOf(pkgName)
                register(installed)
                return listOf(installed.toMap())
            }
        } finally {
            incoming.delete()
        }
    }

    /** Impide que un APK de otro autor sustituya a una extensión instalada. */
    private fun requireSameSigner(current: File, incoming: File) {
        if (!current.exists()) return
        val known = signersOf(current)
        val offered = signersOf(incoming)
        // Sin firma legible en la copia instalada no hay con qué comparar.
        if (known.isEmpty()) return
        if (known.intersect(offered).isEmpty()) {
            throw SecurityException(
                "La firma no coincide con la extensión instalada. " +
                    "Si confías en el nuevo archivo, elimina antes la anterior.",
            )
        }
    }

    @Suppress("DEPRECATION")
    private fun signersOf(file: File): Set<String> = try {
        val manager = context.packageManager
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            manager.getPackageArchiveInfo(
                file.absolutePath,
                PackageManager.GET_SIGNING_CERTIFICATES,
            )?.signingInfo?.let { info ->
                if (info.hasMultipleSigners()) {
                    info.apkContentsSigners
                } else {
                    info.signingCertificateHistory
                }
            }
        } else {
            manager.getPackageArchiveInfo(
                file.absolutePath,
                PackageManager.GET_SIGNATURES,
            )?.signatures
        }
        signatures.orEmpty().filterNotNull().map { it.toCharsString() }.toSet()
    } catch (_: Throwable) {
        emptySet()
    }

    private fun copyLimited(input: InputStream, output: OutputStream) {
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        var total = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            total += read
            if (total > MAX_APK_BYTES) {
                throw IOException("La extensión supera el tamaño máximo permitido.")
            }
            output.write(buffer, 0, read)
        }
    }

    fun remove(pkgName: String): List<Map<String, Any?>> {
        synchronized(lock) {
            File(directory, "$pkgName.apk").delete()
            extensions.remove(pkgName)
            removeSourcesOf(pkgName)
        }
        return list()
    }

    /**
     * Copia los APK instalados a la carpeta elegida con el selector SAF.
     * Devuelve cuántos archivos se copiaron.
     */
    fun exportTo(treeUri: Uri): Int {
        val resolver = context.contentResolver
        val parentId = DocumentsContract.getTreeDocumentId(treeUri)
        val parentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, parentId)
        val apks = directory.listFiles { file ->
            file.isFile && file.extension.equals("apk", ignoreCase = true)
        }?.sortedBy { it.name } ?: emptyList()

        var copied = 0
        for (apk in apks) {
            // Un APK problemático (nombre duplicado, permiso denegado, etc.) no
            // debe abortar la exportación del resto.
            try {
                val documentUri = DocumentsContract.createDocument(
                    resolver,
                    parentUri,
                    "application/vnd.android.package-archive",
                    apk.name,
                ) ?: continue
                resolver.openOutputStream(documentUri)?.use { output ->
                    apk.inputStream().use { input -> input.copyTo(output) }
                } ?: continue
                copied++
            } catch (_: Throwable) {
                // Continuamos con el siguiente archivo.
            }
        }
        return copied
    }

    fun list(): List<Map<String, Any?>> {
        synchronized(lock) {
            ensureLoadedLocked()
            return extensions.values.map { it.toMap() }
        }
    }

    fun invalidate() {
        synchronized(lock) {
            extensions.clear()
            sourcesById.clear()
            loadedSignature = ""
        }
    }

    suspend fun filters(sourceKey: String): List<Map<String, Any?>> {
        val sourceId = parseSourceId(sourceKey)
        val source = requireSource(sourceId).source
        var filters = serializeFilters(filterListOf(source))
        var attempts = 0
        // La descarga inicial de filtros dinámicos puede tardar varios segundos.
        while (hasPendingDynamicFilters(filters) && attempts < 19) {
            delay(500)
            filters = serializeFilters(filterListOf(source))
            attempts++
        }
        return filters
    }

    /**
     * Algunas extensiones cargan sus filtros dinámicos en segundo plano y, en
     * la primera llamada, devuelven sólo un aviso. Esperamos y volvemos a
     * consultar para que la hoja de filtros reciba la lista completa.
     */
    private fun hasPendingDynamicFilters(filters: List<Map<String, Any?>>): Boolean =
        filters.any { filter ->
            filter["type"] == "header" &&
                filter["name"].toString().contains("Tap 'Reset' to load filters")
        }

    suspend fun search(
        sourceKey: String,
        query: String,
        page: Int,
        pageSize: Int,
        selectedFilters: List<Map<String, Any?>> = emptyList(),
    ): Map<String, Any?> {
        val sourceId = parseSourceId(sourceKey)
        val ref = requireSource(sourceId)
        val source = ref.source
        val filters = filterListOf(source)
        applyFilterSelections(filters, selectedFilters)
        val useSearch = query.isNotBlank() || selectedFilters.isNotEmpty()

        val result = try {
            if (useSearch) {
                source.getSearchManga(page, query, filters)
            } else {
                source.getPopularManga(page)
            }
        } catch (error: Throwable) {
            if (!useSearch) source.getLatestUpdates(page) else throw error
        }

        return mapPage(source, sourceId, result, page, pageSize, isHentaiSource(ref))
    }

    private fun parseSourceId(sourceKey: String): Long =
        sourceKey.substringAfter("mihon:", sourceKey).toLongOrNull()
            ?: throw IllegalArgumentException("Fuente de extensión inválida.")

    private fun filterListOf(source: Source): FilterList = try {
        source.getFilterList()
    } catch (_: Throwable) {
        FilterList()
    }

    private fun serializeFilters(filters: FilterList): List<Map<String, Any?>> =
        filters.mapIndexedNotNull { index, filter ->
            serializeFilter(filter, index.toString())
        }

    private fun serializeFilter(filter: Filter<*>, path: String): Map<String, Any?>? = when (filter) {
        is Filter.Header -> mapOf(
            "path" to path,
            "type" to "header",
            "name" to filter.name,
        )

        is Filter.Separator -> mapOf(
            "path" to path,
            "type" to "separator",
            "name" to filter.name,
        )

        is Filter.Group -> mapOf(
            "path" to path,
            "type" to "group",
            "name" to filter.name,
            "children" to filter.state.mapIndexedNotNull { index, child ->
                serializeFilter(child, "$path.$index")
            },
        )

        is Filter.Select<*> -> mapOf(
            "path" to path,
            "type" to "select",
            "name" to filter.name,
            "options" to filter.values.map { it?.toString().orEmpty() },
            "index" to filter.state,
        )

        is Filter.Text -> mapOf(
            "path" to path,
            "type" to "text",
            "name" to filter.name,
            "text" to filter.state,
        )

        is Filter.CheckBox -> mapOf(
            "path" to path,
            "type" to "checkbox",
            "name" to filter.name,
            "checked" to filter.state,
        )

        is Filter.TriState -> mapOf(
            "path" to path,
            "type" to "tristate",
            "name" to filter.name,
            "triState" to filter.state,
        )

        is Filter.Sort -> mapOf(
            "path" to path,
            "type" to "sort",
            "name" to filter.name,
            "options" to filter.values.toList(),
            "index" to filter.state?.index,
            "ascending" to (filter.state?.ascending ?: true),
        )

        else -> null
    }

    /**
     * Aplica sólo los filtros que el usuario cambió. Los índices de ruta
     * (`0`, `2.1`, …) permiten editar también filtros dentro de un grupo.
     */
    private fun applyFilterSelections(
        filters: FilterList,
        selections: List<Map<String, Any?>>,
    ) {
        if (selections.isEmpty()) return
        val byPath = selections.associateBy { it["path"]?.toString().orEmpty() }

        fun apply(filter: Filter<*>, path: String) {
            val selection = byPath[path]
            if (selection != null) {
                when (filter) {
                    is Filter.Select<*> -> {
                        val index = selection["index"].asIntOrNull()
                        if (index != null && index in filter.values.indices) {
                            filter.state = index
                        }
                    }

                    is Filter.Text -> {
                        filter.state = selection["text"]?.toString().orEmpty()
                    }

                    is Filter.CheckBox -> {
                        filter.state = when (val value = selection["checked"]) {
                            is Boolean -> value
                            else -> value?.toString() == "true"
                        }
                    }

                    is Filter.TriState -> {
                        val state = selection["triState"].asIntOrNull()
                        if (state != null && state in 0..2) filter.state = state
                    }

                    is Filter.Sort -> {
                        val index = selection["index"].asIntOrNull()
                        val ascending = selection["ascending"] as? Boolean ?: true
                        if (index != null && index in filter.values.indices) {
                            filter.state = Filter.Sort.Selection(index, ascending)
                        }
                    }

                    else -> Unit
                }
            }

            if (filter is Filter.Group) {
                filter.state.forEachIndexed { index, child ->
                    apply(child, "$path.$index")
                }
            }
        }

        filters.forEachIndexed { index, filter -> apply(filter, index.toString()) }
    }

    suspend fun details(mangaId: String): Map<String, Any?> {
        val decoded = decodeManga(mangaId)
        val ref = requireSource(decoded.sourceId)
        val source = ref.source
        val manga = decoded.manga
        val update = withMangaUpdateLock(decoded.sourceId, manga.url) {
            source.getMangaUpdate(manga, emptyList(), true, false)
        }
        val details = update.manga
        ensureMangaIdentity(details, manga)
        val mapped = mapManga(source, decoded.sourceId, details, isHentaiSource(ref))
        // Conservamos el ID que la interfaz ya conoce: `mapManga` vuelve a
        // codificarlo con la portada, descripción y estado del detalle, que
        // pueden diferir del listado y romperían favoritos e historial.
        return mapped.toMutableMap().apply { this["id"] = mangaId }
    }

    suspend fun chapters(mangaId: String): List<Map<String, Any?>> {
        val decoded = decodeManga(mangaId)
        val ref = requireSource(decoded.sourceId)
        val source = ref.source
        val manga = decoded.manga
        val update = withMangaUpdateLock(decoded.sourceId, manga.url) {
            source.getMangaUpdate(manga, emptyList(), false, true)
        }
        val chapters = update.chapters
        return chapters.mapNotNull { chapter ->
            mapChapter(source, decoded.sourceId, manga, chapter, mangaId)
        }
    }

    private fun isHentaiSource(ref: SourceRef): Boolean {
        val values = listOf(ref.extension.name, ref.extension.pkgName, ref.source.name)
        return values.any { value ->
            HENTAI_KEYWORDS.any { keyword -> value.contains(keyword, ignoreCase = true) }
        }
    }

    /**
     * Las extensiones Mihon 1.6 rechazan dos llamadas simultáneas a
     * `getMangaUpdate` para la misma obra. Flutter pide detalles y capítulos en
     * paralelo, así que serializamos ambas operaciones por fuente y manga.
     */
    private suspend fun <T> withMangaUpdateLock(sourceId: Long, mangaUrl: String, block: suspend () -> T): T {
        val key = "$sourceId:$mangaUrl"
        val entry = synchronized(updateLocksGuard) {
            updateLocks.getOrPut(key) { UpdateLock() }.also { it.users++ }
        }
        try {
            return entry.mutex.withLock { block() }
        } finally {
            synchronized(updateLocksGuard) {
                entry.users--
                if (entry.users == 0) updateLocks.remove(key, entry)
            }
        }
    }

    private class UpdateLock(val mutex: Mutex = Mutex()) {
        var users: Int = 0
    }

    suspend fun pages(chapterId: String): List<Map<String, Any?>> {
        val decoded = decodeChapter(chapterId)
        val source = requireSource(decoded.sourceId).source
        val pages = source.getPageList(decoded.chapter)
        val result = mutableListOf<Map<String, Any?>>()
        for (page in pages) {
            val url = page.imageUrl ?: if (source is HttpSource) {
                try {
                    source.getImageUrl(page)
                } catch (_: Throwable) {
                    null
                }
            } else {
                null
            }
            if (url.isNullOrBlank()) continue
            page.imageUrl = url
            val headers = if (source is HttpSource) {
                try {
                    source.imageHeadersFor(page)
                } catch (_: Throwable) {
                    emptyMap()
                }
            } else {
                emptyMap()
            }
            result.add(mapOf("url" to url, "headers" to headers))
        }
        return result
    }

    private fun requireSource(sourceId: Long): SourceRef {
        synchronized(lock) {
            ensureLoadedLocked()
            return sourcesById[sourceId]
                ?: throw IllegalArgumentException("La extensión no está instalada o fue deshabilitada.")
        }
    }

    private var loadedSignature = ""

    private fun directorySignature(): String =
        directory.listFiles { file -> file.isFile && file.extension == "apk" }
            ?.sortedBy { it.name }
            ?.joinToString("|") { "${it.name}:${it.length()}:${it.lastModified()}" }
            .orEmpty()

    private fun ensureLoadedLocked() {
        val signature = directorySignature()
        if (signature == loadedSignature && extensions.isNotEmpty()) return
        extensions.clear()
        sourcesById.clear()
        directory.listFiles { file -> file.isFile && file.extension == "apk" }
            ?.sortedBy { it.name }
            ?.forEach { register(readExtension(it, it.nameWithoutExtension)) }
        loadedSignature = signature
    }

    private fun removeSourcesOf(pkgName: String) {
        sourcesById.entries.removeAll { it.value.extension.pkgName == pkgName }
    }

    /**
     * Android 14+ rejects writable dex files in [PathClassLoader]. Extension
     * APKs live in app-private storage, so they must be made read-only before
     * they are loaded.
     */
    private fun markReadOnly(file: File) {
        if (file.canWrite() && !file.setReadOnly()) {
            throw IllegalStateException("No se pudo bloquear la escritura de la extensión.")
        }
    }

    private fun register(extension: InstalledExtension) {
        extensions[extension.pkgName] = extension
        extension.sources.forEach { sourcesById[it.id] = SourceRef(extension, it) }
    }

    private fun readExtension(file: File, fallbackPkgName: String): InstalledExtension {
        val packageInfo = archivePackageInfo(file.absolutePath)
        val pkgName = packageInfo?.packageName ?: fallbackPkgName
        if (packageInfo == null) {
            return InstalledExtension(
                pkgName = pkgName,
                name = pkgName,
                versionName = "",
                versionCode = 0,
                sources = emptyList(),
                error = "APK inválido o corrupto.",
            )
        }

        return try {
            val appInfo = packageInfo.applicationInfo
                ?: throw IllegalStateException("El APK no tiene ApplicationInfo.")
            if (appInfo.sourceDir == null) appInfo.sourceDir = file.absolutePath
            if (appInfo.publicSourceDir == null) appInfo.publicSourceDir = file.absolutePath

            val metaData = appInfo.metaData
                ?: throw IllegalStateException("El APK no tiene metadatos.")
            val sourceClasses = metaData.getString("tachiyomi.extension.class")
                ?.takeIf { it.isNotBlank() }
                ?: throw IllegalStateException("Falta tachiyomi.extension.class en el manifiesto.")

            markReadOnly(file)
            val classLoader = PathClassLoader(file.absolutePath, context.classLoader)
            val sources = sourceClasses.split(";")
                .map { it.trim() }
                .filter { it.isNotEmpty() }
                .map { name ->
                    if (name.startsWith(".")) pkgName + name else name
                }
                .flatMap { className ->
                    val instance = Class.forName(className, true, classLoader)
                        .getDeclaredConstructor()
                        .newInstance()
                    when (instance) {
                        is Source -> listOf(instance)
                        is SourceFactory -> instance.createSources()
                        else -> throw IllegalStateException("Clase desconocida: $className")
                    }
                }
                .distinctBy { it.id }

            val name = metaData.getString("tachiyomix.name")
                ?: metaData.getString("tachiyomi.extension.name")
                ?: pkgName

            InstalledExtension(
                pkgName = pkgName,
                name = name,
                versionName = packageInfo.versionName.orEmpty(),
                versionCode = longVersionCode(packageInfo),
                sources = sources,
                nsfw = metaData.isNsfw(),
            )
        } catch (error: Throwable) {
            InstalledExtension(
                pkgName = pkgName,
                name = packageInfo.applicationInfo?.nonLocalizedLabel?.toString() ?: pkgName,
                versionName = packageInfo.versionName.orEmpty(),
                versionCode = longVersionCode(packageInfo),
                sources = emptyList(),
                error = rootMessage(error),
            )
        }
    }

    private fun android.os.Bundle.isNsfw(): Boolean {
        val flag = get("tachiyomi.extension.nsfw")
        val nsfw = when (flag) {
            is Boolean -> flag
            is String -> flag.equals("true", true) || flag == "1"
            is Number -> flag.toInt() != 0
            else -> false
        }
        val warning = when (val value = get("tachiyomix.contentWarning")) {
            is Number -> value.toInt()
            is String -> value.toIntOrNull() ?: 0
            else -> 0
        }
        return nsfw || warning >= 2
    }

    private fun archivePackageInfo(path: String) = try {
        context.packageManager.getPackageArchiveInfo(path, PACKAGE_FLAGS)
    } catch (_: Throwable) {
        null
    }

    private fun sourceLanguage(source: Source): String =
        source.language.ifBlank { (source as? CatalogueSource)?.lang.orEmpty() }

    private fun genresOf(manga: SManga): List<String> = manga.genres.ifEmpty {
        manga.genre
            ?.split(',')
            ?.map { it.trim() }
            ?.filter { it.isNotEmpty() }
            .orEmpty()
    }

    private fun SManga.safeUrl(): String? = runCatching { url }.getOrNull()

    private fun SManga.safeTitle(): String? = runCatching { title }.getOrNull()

    private fun SChapter.safeUrl(): String? = runCatching { url }.getOrNull()

    private fun SChapter.safeName(): String? = runCatching { name }.getOrNull()

    /**
     * Algunos parsers devuelven un `SManga` nuevo sin `url` cuando el detalle
     * falla parcialmente. En ese caso conservamos los datos del manga que ya
     * conocemos para poder seguir navegando y actualizando la obra.
     */
    private fun ensureMangaIdentity(target: SManga, fallback: SManga? = null) {
        if (target.safeUrl().isNullOrBlank()) {
            val url = fallback?.safeUrl()
            if (!url.isNullOrBlank()) target.url = url
        }
        if (target.safeTitle().isNullOrBlank()) {
            val title = fallback?.safeTitle()
            if (!title.isNullOrBlank()) target.title = title
        }
    }

    private fun longVersionCode(packageInfo: android.content.pm.PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            packageInfo.versionCode.toLong()
        }
    }

    private fun InstalledExtension.toMap(): Map<String, Any?> = mapOf(
        "pkgName" to pkgName,
        "name" to name,
        "versionName" to versionName,
        "versionCode" to versionCode,
        "nsfw" to nsfw,
        "error" to error,
        "sources" to sources.map { source ->
            mapOf(
                "id" to source.id,
                "name" to source.name,
                "lang" to sourceLanguage(source),
                "supportsLatest" to source.supportsLatest,
            )
        },
    )

    private fun mapPage(
        source: Source,
        sourceId: Long,
        page: MangasPage,
        pageNumber: Int,
        pageSize: Int,
        adultSource: Boolean = false,
    ): Map<String, Any?> {
        val items = page.mangas.mapNotNull { manga ->
            ensureMangaIdentity(manga)
            if (manga.safeUrl().isNullOrBlank() || manga.safeTitle().isNullOrBlank()) {
                null
            } else {
                mapManga(source, sourceId, manga, adultSource)
            }
        }
        val size = pageSize.coerceAtLeast(items.size).coerceAtLeast(1)
        // Cuando la fuente tiene más páginas sólo podemos estimar el total
        // como cota inferior; al llegar al final usamos el conteo real.
        val total = if (page.hasNextPage) {
            (pageNumber - 1).coerceAtLeast(0) * size + items.size + 1
        } else {
            (pageNumber - 1).coerceAtLeast(0) * size + items.size
        }
        return mapOf(
            "items" to items,
            "total" to total,
            "hasMore" to page.hasNextPage,
        )
    }

    private fun mapManga(
        source: Source,
        sourceId: Long,
        manga: SManga,
        adultSource: Boolean = false,
    ): Map<String, Any?> {
        val cover = absoluteImage(source, manga.thumbnail_url)
        val language = sourceLanguage(source)
        val genres = genresOf(manga)
        // Las extensiones hentai no suelen declarar `contentRating`; sin esto
        // sus mangas quedan como "safe" y el filtro de la sección +18 los
        // descarta aunque la fuente sea inequívocamente adulta.
        val contentRating = if (adultSource) {
            SManga.ContentRating.ADULT
        } else {
            manga.contentRating
        }
        return mapOf(
            "id" to encodeMangaId(sourceId, manga, cover, contentRating),
            "title" to manga.title,
            "altTitles" to manga.altTitles,
            "description" to (manga.description ?: ""),
            "author" to manga.author,
            "artist" to manga.artist,
            "status" to statusName(manga.status),
            "contentRating" to contentRatingName(contentRating),
            "tags" to genres.map { genre ->
                mapOf("id" to genre, "name" to genre, "group" to "genre")
            },
            "originalLanguage" to (manga.language ?: language),
            "availableTranslatedLanguages" to listOfNotNull(language.takeIf { it.isNotBlank() }),
            "coverUrl" to cover,
            "coverHeaders" to coverHeaders(source, cover),
            "sourceId" to "mihon",
        )
    }

    /**
     * Cabeceras que las extensiones esperan al descargar miniaturas. Las
     * imágenes de Flutter se piden fuera de OkHttp, así que también añadimos
     * las cookies acumuladas para el host de la portada.
     */
    private fun coverHeaders(source: Source, cover: String?): Map<String, String> {
        if (cover.isNullOrBlank() || source !is HttpSource) return emptyMap()
        val result = linkedMapOf<String, String>()
        try {
            val headers = source.headers
            for (index in 0 until headers.size) {
                result[headers.name(index)] = headers.value(index)
            }
        } catch (_: Throwable) {
            // Seguimos con las cabeceras mínimas.
        }
        if (result.keys.none { it.equals("User-Agent", ignoreCase = true) }) {
            result["User-Agent"] = TachiyomiRuntime.userAgent
        }
        val url = cover.toHttpUrlOrNull()
        if (url != null) {
            try {
                val cookies = source.client.cookieJar.loadForRequest(url)
                if (cookies.isNotEmpty()) {
                    result["Cookie"] = cookies.joinToString("; ") {
                        "${it.name}=${it.value}"
                    }
                }
            } catch (_: Throwable) {
                // Las cookies son opcionales.
            }
        }
        return result
    }

    private fun mapChapter(
        source: Source,
        sourceId: Long,
        manga: SManga,
        chapter: SChapter,
        mangaId: String,
    ): Map<String, Any?>? {
        val chapterUrl = chapter.safeUrl()?.takeIf { it.isNotBlank() } ?: return null
        val chapterName = chapter.safeName().orEmpty()
        val number = chapter.number?.takeIf { it.isNotBlank() }
            ?: chapter.chapter_number.takeIf { it >= 0f }?.toString()
        val groupNames = chapter.scanlators.ifEmpty {
            listOfNotNull(chapter.scanlator?.takeIf { it.isNotBlank() })
        }
        return mapOf(
            "id" to encodeChapterId(sourceId, manga, chapter, chapterUrl, chapterName),
            "mangaId" to mangaId,
            "title" to chapterName,
            "chapter" to number,
            "volume" to chapter.volume,
            "translatedLanguage" to (chapter.language ?: sourceLanguage(source)),
            "pages" to 0,
            "publishAt" to chapter.date_upload.takeIf { it > 0 },
            "scanlationGroups" to groupNames,
        )
    }

    private fun encodeMangaId(
        sourceId: Long,
        manga: SManga,
        cover: String?,
        contentRating: SManga.ContentRating = manga.contentRating,
    ): String {
        val json = JSONObject()
            .put("u", manga.url)
            .put("t", manga.title)
            .put("i", cover ?: JSONObject.NULL)
            .put("a", manga.author ?: JSONObject.NULL)
            .put("ar", manga.artist ?: JSONObject.NULL)
            .put("d", manga.description ?: JSONObject.NULL)
            .put("s", manga.status)
            .put("l", manga.language ?: JSONObject.NULL)
            .put("cr", contentRating.ordinal)
            .put("g", JSONArray(genresOf(manga)))
            .put("mm", manga.memo.toString())
        return "mihon.$sourceId.m.${encode(json.toString())}"
    }

    private fun encodeChapterId(
        sourceId: Long,
        manga: SManga,
        chapter: SChapter,
        chapterUrl: String,
        chapterName: String,
    ): String {
        val json = JSONObject()
            .put("u", chapterUrl)
            .put("n", chapterName)
            .put("num", chapter.number ?: JSONObject.NULL)
            .put("cn", chapter.chapter_number)
            .put("v", chapter.volume ?: JSONObject.NULL)
            .put("mu", manga.url)
            .put("mt", manga.title)
            .put("cm", chapter.memo.toString())
        return "mihon.$sourceId.c.${encode(json.toString())}"
    }

    private fun decodeManga(id: String): DecodedManga {
        val parts = id.split('.', limit = 4)
        require(parts.size == 4 && parts[0] == "mihon" && parts[2] == "m") {
            "ID de manga de extensión inválido."
        }
        val sourceId = parts[1].toLong()
        val json = JSONObject(decode(parts[3]))
        val manga = SManga.create()
        manga.url = json.optString("u")
        manga.title = json.optString("t")
        manga.thumbnail_url = json.textOrNull("i")
        manga.author = json.textOrNull("a")
        manga.artist = json.textOrNull("ar")
        manga.description = json.textOrNull("d")
        manga.status = json.optInt("s", SManga.UNKNOWN)
        manga.language = json.textOrNull("l")
        manga.contentRating = when (json.optInt("cr", 0)) {
            1 -> SManga.ContentRating.SUGGESTIVE
            2 -> SManga.ContentRating.ADULT
            else -> SManga.ContentRating.SAFE
        }
        val genres = json.optJSONArray("g").toStringList()
        manga.genres = genres
        manga.genre = genres.joinToString(", ").takeIf { it.isNotBlank() }
        manga.memo = parseJsonObject(json.optString("mm"))
        return DecodedManga(sourceId, manga)
    }

    private fun decodeChapter(id: String): DecodedChapter {
        val parts = id.split('.', limit = 4)
        require(parts.size == 4 && parts[0] == "mihon" && parts[2] == "c") {
            "ID de capítulo de extensión inválido."
        }
        val sourceId = parts[1].toLong()
        val json = JSONObject(decode(parts[3]))
        val chapter = SChapter.create()
        chapter.url = json.optString("u")
        chapter.name = json.optString("n")
        chapter.number = json.textOrNull("num")
        chapter.chapter_number = json.optDouble("cn", -1.0).toFloat()
        chapter.volume = json.textOrNull("v")
        chapter.memo = parseJsonObject(json.optString("cm"))
        return DecodedChapter(sourceId, chapter)
    }

    private fun absoluteImage(source: Source, url: String?): String? {
        val value = url?.trim().orEmpty()
        if (value.isEmpty()) return null
        if (value.startsWith("http://") || value.startsWith("https://") || value.startsWith("data:")) {
            return value
        }
        val base = (source as? HttpSource)?.baseUrl
        if (base.isNullOrBlank()) return value
        return base.trimEnd('/') + "/" + value.trimStart('/')
    }

    private fun statusName(status: Int): String = when (status) {
        SManga.ONGOING -> "ongoing"
        SManga.COMPLETED -> "completed"
        SManga.CANCELLED -> "cancelled"
        SManga.ON_HIATUS -> "hiatus"
        else -> ""
    }

    private fun contentRatingName(rating: SManga.ContentRating): String = when (rating) {
        SManga.ContentRating.SUGGESTIVE -> "suggestive"
        SManga.ContentRating.ADULT -> "pornographic"
        SManga.ContentRating.SAFE -> "safe"
    }

    /** `optString` convierte un `null` de JSON en el texto "null". */
    private fun JSONObject.textOrNull(key: String): String? =
        if (isNull(key)) null else optString(key).takeIf { it.isNotBlank() }

    private fun JSONArray?.toStringList(): List<String> {
        if (this == null) return emptyList()
        return (0 until length()).map { optString(it) }.filter { it.isNotBlank() }
    }

    private fun Any?.asIntOrNull(): Int? = when (this) {
        is Number -> toInt()
        is String -> toIntOrNull()
        else -> null
    }

    private fun encode(value: String): String = Base64.encodeToString(
        value.toByteArray(Charsets.UTF_8),
        Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING,
    )

    private fun parseJsonObject(value: String?): JsonObject {
        val raw = value?.takeIf { it.isNotBlank() && it != "null" } ?: return JsonObject(emptyMap())
        return (runCatching { Json.parseToJsonElement(raw) }.getOrNull() as? JsonObject)
            ?: JsonObject(emptyMap())
    }

    private fun decode(value: String): String {
        val padded = when (value.length % 4) {
            2 -> "$value=="
            3 -> "$value="
            else -> value
        }
        return String(Base64.decode(padded, Base64.URL_SAFE or Base64.NO_WRAP), Charsets.UTF_8)
    }

    private fun rootMessage(error: Throwable): String {
        var current = error
        while (current.cause != null && current.cause !== current) {
            current = current.cause!!
        }
        return "${current.javaClass.simpleName}: ${current.message ?: "error desconocido"}"
    }

    private data class DecodedManga(val sourceId: Long, val manga: SManga)
    private data class DecodedChapter(val sourceId: Long, val chapter: SChapter)

    companion object {
        private const val PACKAGE_FLAGS = PackageManager.GET_META_DATA or
            PackageManager.GET_CONFIGURATIONS

        private const val MAX_APK_BYTES = 64L * 1024 * 1024

        private val HENTAI_KEYWORDS = listOf(
            "hentai",
            "nhentai",
            "e-hentai",
            "exhentai",
            "hitomi",
            "fakku",
            "tsumino",
            "pururin",
        )
    }
}

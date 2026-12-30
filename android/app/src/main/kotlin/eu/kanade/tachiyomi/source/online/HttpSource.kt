package eu.kanade.tachiyomi.source.online

import com.yomu.yomu.extensions.TachiyomiRuntime
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.NetworkHelper
import eu.kanade.tachiyomi.network.asObservableSuccess
import eu.kanade.tachiyomi.network.awaitSingle
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import okhttp3.Headers
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import rx.Observable
import java.net.URI
import java.net.URISyntaxException
import java.security.MessageDigest

/**
 * Runtime implementation of the classic Tachiyomi `HttpSource` contract.
 *
 * It intentionally keeps the legacy Observable helpers so extensions built
 * against older extension-lib releases can still resolve their superclass.
 */
abstract class HttpSource : CatalogueSource {

    protected val network: NetworkHelper
        get() = TachiyomiRuntime.network

    abstract val baseUrl: String

    open fun getHomeUrl(): String = baseUrl

    open val versionId: Int = 1

    override val id: Long by lazy { generateId(name, lang, versionId) }

    val headers: Headers by lazy { headersBuilder().build() }

    open val client: OkHttpClient
        get() = network.client

    protected fun generateId(name: String, lang: String, versionId: Int): Long {
        val key = "${name.lowercase()}/$lang/$versionId"
        val bytes = MessageDigest.getInstance("MD5").digest(key.toByteArray())
        return (0..7).map { bytes[it].toLong() and 0xff shl 8 * (7 - it) }
            .reduce(Long::or) and Long.MAX_VALUE
    }

    protected open fun headersBuilder(): Headers.Builder = Headers.Builder().apply {
        add("User-Agent", network.defaultUserAgentProvider())
    }

    override fun toString(): String = "$name (${lang.uppercase()})"

    @Suppress("DEPRECATION")
    open override fun fetchPopularManga(page: Int): Observable<MangasPage> {
        return client.newCall(popularMangaRequest(page))
            .asObservableSuccess()
            .map { response -> popularMangaParse(response) }
    }

    protected open fun popularMangaRequest(page: Int): Request =
        throw UnsupportedOperationException("popularMangaRequest not implemented")

    protected open fun popularMangaParse(response: Response): MangasPage =
        throw UnsupportedOperationException("popularMangaParse not implemented")

    @Suppress("DEPRECATION")
    open override fun fetchSearchManga(page: Int, query: String, filters: FilterList): Observable<MangasPage> {
        return client.newCall(searchMangaRequest(page, query, filters))
            .asObservableSuccess()
            .map { response -> searchMangaParse(response) }
    }

    protected open fun searchMangaRequest(page: Int, query: String, filters: FilterList): Request =
        throw UnsupportedOperationException("searchMangaRequest not implemented")

    protected open fun searchMangaParse(response: Response): MangasPage =
        throw UnsupportedOperationException("searchMangaParse not implemented")

    @Suppress("DEPRECATION")
    open override fun fetchLatestUpdates(page: Int): Observable<MangasPage> {
        return client.newCall(latestUpdatesRequest(page))
            .asObservableSuccess()
            .map { response -> latestUpdatesParse(response) }
    }

    protected open fun latestUpdatesRequest(page: Int): Request =
        throw UnsupportedOperationException("latestUpdatesRequest not implemented")

    protected open fun latestUpdatesParse(response: Response): MangasPage =
        throw UnsupportedOperationException("latestUpdatesParse not implemented")

    @Suppress("DEPRECATION")
    open override fun fetchMangaDetails(manga: SManga): Observable<SManga> {
        return client.newCall(mangaDetailsRequest(manga))
            .asObservableSuccess()
            .map { response -> mangaDetailsParse(response).apply { initialized = true } }
    }

    open fun mangaDetailsRequest(manga: SManga): Request = GET(baseUrl + manga.url, headers)

    protected open fun mangaDetailsParse(response: Response): SManga =
        throw UnsupportedOperationException("mangaDetailsParse not implemented")

    @Suppress("DEPRECATION")
    open override fun fetchChapterList(manga: SManga): Observable<List<SChapter>> {
        return client.newCall(chapterListRequest(manga))
            .asObservableSuccess()
            .map { response -> chapterListParse(response) }
    }

    protected open fun chapterListRequest(manga: SManga): Request = GET(baseUrl + manga.url, headers)

    protected open fun chapterListParse(response: Response): List<SChapter> =
        throw UnsupportedOperationException("chapterListParse not implemented")

    @Suppress("DEPRECATION")
    open override fun fetchPageList(chapter: SChapter): Observable<List<Page>> {
        return client.newCall(pageListRequest(chapter))
            .asObservableSuccess()
            .map { response -> pageListParse(response) }
    }

    protected open fun pageListRequest(chapter: SChapter): Request = GET(baseUrl + chapter.url, headers)

    protected open fun pageListParse(response: Response): List<Page> =
        throw UnsupportedOperationException("pageListParse not implemented")

    @Suppress("DEPRECATION")
    open fun fetchImageUrl(page: Page): Observable<String> {
        return client.newCall(imageUrlRequest(page))
            .asObservableSuccess()
            .map { response -> imageUrlParse(response) }
    }

    open suspend fun getImageUrl(page: Page): String {
        page.imageUrl?.let { return it }
        @Suppress("DEPRECATION")
        return fetchImageUrl(page).awaitSingle()
    }

    protected open fun imageUrlRequest(page: Page): Request = GET(page.url, headers)

    protected open fun imageUrlParse(response: Response): String =
        throw UnsupportedOperationException("imageUrlParse not implemented")

    protected open fun imageRequest(page: Page): Request = GET(page.imageUrl!!, headers)

    /**
     * Headers necesarios para descargar la imagen fuera del cliente OkHttp
     * (Flutter). Incluye los que la extensión añada en `imageRequest` y las
     * cookies acumuladas por el `CookieJar` de la fuente.
     */
    fun imageHeadersFor(page: Page): Map<String, String> {
        val imageUrl = page.imageUrl ?: return emptyMap()
        val result = linkedMapOf<String, String>()
        try {
            val requestHeaders = imageRequest(page).headers
            for (index in 0 until requestHeaders.size) {
                result[requestHeaders.name(index)] = requestHeaders.value(index)
            }
        } catch (_: Throwable) {
            // Si la petición falla, al menos enviamos las cabeceras base.
        }
        if (result.keys.none { it.equals("User-Agent", ignoreCase = true) }) {
            result["User-Agent"] = network.defaultUserAgentProvider()
        }
        val url = imageUrl.toHttpUrlOrNull()
        if (url != null) {
            val cookies = client.cookieJar.loadForRequest(url)
            if (cookies.isNotEmpty()) {
                result["Cookie"] = cookies.joinToString("; ") { cookie ->
                    "${cookie.name}=${cookie.value}"
                }
            }
        }
        return result
    }

    fun SChapter.setUrlWithoutDomain(url: String) {
        this.url = getUrlWithoutDomain(url)
    }

    fun SManga.setUrlWithoutDomain(url: String) {
        this.url = getUrlWithoutDomain(url)
    }

    private fun getUrlWithoutDomain(orig: String): String {
        return try {
            val uri = URI(orig.replace(" ", "%20"))
            var out = uri.path
            if (uri.query != null) {
                out += "?" + uri.query
            }
            if (uri.fragment != null) {
                out += "#" + uri.fragment
            }
            out
        } catch (_: URISyntaxException) {
            orig
        }
    }

    open fun getMangaUrl(manga: SManga): String {
        @Suppress("DEPRECATION")
        return mangaDetailsRequest(manga).url.toString()
    }

    open fun getChapterUrl(chapter: SChapter): String {
        @Suppress("DEPRECATION")
        return pageListRequest(chapter).url.toString()
    }
}

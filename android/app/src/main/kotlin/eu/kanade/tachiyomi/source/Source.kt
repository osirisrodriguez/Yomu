package eu.kanade.tachiyomi.source

import eu.kanade.tachiyomi.network.awaitSingle
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import rx.Observable

/**
 * Runtime implementation of the Tachiyomi/Mihon source contract.
 *
 * It keeps both the modern suspend API (`get*`) and the legacy Observable API
 * (`fetch*`). The suspend methods default to the legacy ones so extensions
 * compiled against older extension-lib versions keep working, while modern
 * extensions can override the suspend methods directly.
 */
@Suppress("Unused")
interface Source {

    val id: Long

    val name: String

    val language: String
        get() = ""

    val supportsLatest: Boolean

    fun getFilterList(): FilterList = FilterList()

    @Deprecated("Use fetchPopularManga for legacy sources")
    fun fetchPopularManga(page: Int): Observable<MangasPage> =
        throw UnsupportedOperationException("fetchPopularManga not implemented")

    @Deprecated("Use fetchLatestUpdates for legacy sources")
    fun fetchLatestUpdates(page: Int): Observable<MangasPage> =
        throw UnsupportedOperationException("fetchLatestUpdates not implemented")

    @Deprecated("Use fetchSearchManga for legacy sources")
    fun fetchSearchManga(page: Int, query: String, filters: FilterList): Observable<MangasPage> =
        throw UnsupportedOperationException("fetchSearchManga not implemented")

    @Deprecated("Use fetchMangaDetails for legacy sources")
    fun fetchMangaDetails(manga: SManga): Observable<SManga> =
        throw UnsupportedOperationException("fetchMangaDetails not implemented")

    @Deprecated("Use fetchChapterList for legacy sources")
    fun fetchChapterList(manga: SManga): Observable<List<SChapter>> =
        throw UnsupportedOperationException("fetchChapterList not implemented")

    @Deprecated("Use fetchPageList for legacy sources")
    fun fetchPageList(chapter: SChapter): Observable<List<Page>> =
        throw UnsupportedOperationException("fetchPageList not implemented")

    suspend fun getPopularManga(page: Int): MangasPage = fetchPopularManga(page).awaitSingle()

    suspend fun getLatestUpdates(page: Int): MangasPage = fetchLatestUpdates(page).awaitSingle()

    suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage =
        fetchSearchManga(page, query, filters).awaitSingle()

    suspend fun getMangaUpdate(
        manga: SManga,
        chapters: List<SChapter>,
        fetchDetails: Boolean,
        fetchChapters: Boolean,
    ): SMangaUpdate {
        val details = if (fetchDetails) fetchMangaDetails(manga).awaitSingle() else manga
        val chapterList = if (fetchChapters) fetchChapterList(manga).awaitSingle() else chapters
        return SMangaUpdate(details, chapterList)
    }

    suspend fun getPageList(chapter: SChapter): List<Page> = fetchPageList(chapter).awaitSingle()
}

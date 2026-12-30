package eu.kanade.tachiyomi.source

import eu.kanade.tachiyomi.source.model.SManga

@Suppress("Unused")
@Deprecated("Use Source interface directly", ReplaceWith("Source"))
interface CatalogueSource : Source {

    /**
     * An ISO 639-1 compliant language code (two letters in lower case).
     */
    @Deprecated("Use the language API instead", ReplaceWith("language"))
    val lang: String
        get() = language

    val supportsRelatedMangas: Boolean
        get() = false

    val disableRelatedMangasBySearch: Boolean
        get() = false

    val disableRelatedMangas: Boolean
        get() = false

    suspend fun fetchRelatedMangaList(manga: SManga): List<SManga> = emptyList()
}

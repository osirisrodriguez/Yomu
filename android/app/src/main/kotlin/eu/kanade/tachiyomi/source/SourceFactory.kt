package eu.kanade.tachiyomi.source

/**
 * A factory for creating sources at runtime.
 */
@Suppress("Unused")
interface SourceFactory {
    fun createSources(): List<Source>
}

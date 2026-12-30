package eu.kanade.tachiyomi.source.model

import kotlinx.serialization.json.JsonObject

@Suppress("UNUSED", "PropertyName")
interface SChapter {

    var url: String

    var name: String

    var volume: String?

    @Deprecated("Provide SChapter.number instead")
    var chapter_number: Float

    var number: String?

    @Deprecated("Provide SChapter.scanlators instead")
    var scanlator: String?

    var scanlators: List<String>

    var date_upload: Long

    var language: String?

    var locked: Boolean

    var note: String?

    var memo: JsonObject

    companion object {
        fun create(): SChapter = SChapterImpl()
    }
}

class SChapterImpl : SChapter {

    override lateinit var url: String
    override lateinit var name: String
    override var volume: String? = null
    override var chapter_number: Float = -1f
    override var number: String? = null
    override var scanlator: String? = null
    override var scanlators: List<String> = emptyList()
    override var date_upload: Long = 0L
    override var language: String? = null
    override var locked: Boolean = false
    override var note: String? = null
    override var memo: JsonObject = JsonObject(emptyMap())
}

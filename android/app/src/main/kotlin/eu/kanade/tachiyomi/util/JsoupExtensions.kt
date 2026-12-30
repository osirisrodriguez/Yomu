package eu.kanade.tachiyomi.util

import okhttp3.Response
import org.jsoup.Jsoup
import org.jsoup.nodes.Document

/**
 * Returns a Jsoup document for this response.
 */
@Suppress("Unused", "UnusedReceiverParameter")
fun Response.asJsoup(html: String? = null): Document {
    val content = html ?: body.string()
    return Jsoup.parse(content, request.url.toString())
}

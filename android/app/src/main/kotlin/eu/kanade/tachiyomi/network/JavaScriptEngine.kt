package eu.kanade.tachiyomi.network

import android.annotation.SuppressLint
import android.content.Context
import android.webkit.WebView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.json.JSONTokener
import kotlin.coroutines.resume

/**
 * Minimal JavaScript evaluator backed by WebView. Extensions commonly use it to
 * deobfuscate tokens or to evaluate small snippets from a page.
 */
@Suppress("Unused")
class JavaScriptEngine(private val context: Context) {

    @SuppressLint("SetJavaScriptEnabled")
    suspend fun <T> evaluate(script: String): T = withContext(Dispatchers.Main) {
        suspendCancellableCoroutine { continuation ->
            val webView = WebView(context)
            webView.settings.javaScriptEnabled = true
            webView.evaluateJavascript(script) { result ->
                val value = parseResult(result)
                webView.destroy()
                if (!continuation.isCancelled) {
                    @Suppress("UNCHECKED_CAST")
                    continuation.resume(value as T)
                }
            }
        }
    }

    private fun parseResult(raw: String?): Any? {
        if (raw == null || raw == "null" || raw == "undefined") return null
        return try {
            JSONTokener(raw).nextValue()
        } catch (_: Throwable) {
            raw.removeSurrounding("\"")
        }
    }
}

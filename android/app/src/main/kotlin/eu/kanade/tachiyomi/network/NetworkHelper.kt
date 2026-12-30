package eu.kanade.tachiyomi.network

import android.content.Context
import com.yomu.yomu.extensions.CloudflareInterceptor
import com.yomu.yomu.extensions.TachiyomiRuntime
import com.yomu.yomu.extensions.UncaughtExceptionInterceptor
import com.yomu.yomu.extensions.UserAgentInterceptor
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * Runtime implementation of the host network service.
 */
@Suppress("Unused")
class NetworkHelper(@Suppress("UNUSED_PARAMETER") context: Context) {

    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .writeTimeout(30, TimeUnit.SECONDS)
        .followRedirects(true)
        .followSslRedirects(true)
        .cookieJar(MemoryCookieJar)
        .addInterceptor(UncaughtExceptionInterceptor())
        .addInterceptor(UserAgentInterceptor())
        .addInterceptor(CloudflareInterceptor())
        .build()

    fun defaultUserAgentProvider(): String = TachiyomiRuntime.userAgent
}

private object MemoryCookieJar : CookieJar {

    private val cookies = ConcurrentHashMap<String, MutableList<Cookie>>()

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        val key = url.host
        val stored = this.cookies.getOrPut(key) { mutableListOf() }
        synchronized(stored) {
            for (cookie in cookies) {
                stored.removeAll { it.name == cookie.name && it.path == cookie.path }
                if (cookie.expiresAt > System.currentTimeMillis()) stored.add(cookie)
            }
        }
    }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val stored = cookies[url.host] ?: return emptyList()
        val now = System.currentTimeMillis()
        synchronized(stored) {
            stored.removeAll { it.expiresAt <= now }
            return stored.filter { it.matches(url) }
        }
    }
}

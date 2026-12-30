package com.yomu.yomu.extensions

import okhttp3.Interceptor
import okhttp3.Response

class UncaughtExceptionInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response = chain.proceed(chain.request())
}

/**
 * Garantiza que toda petición lleve un User-Agent de navegador cuando la
 * extensión no define uno propio.
 */
class UserAgentInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        if (!request.header("User-Agent").isNullOrBlank()) return chain.proceed(request)
        return chain.proceed(
            request.newBuilder()
                .header("User-Agent", TachiyomiRuntime.userAgent)
                .build(),
        )
    }
}

/**
 * Reintenta una vez las respuestas bloqueadas por Cloudflare añadiendo
 * cabeceras de navegador. No resuelve los desafíos JavaScript (eso requeriría
 * un WebView), pero sí los bloqueos basados en UA o en cabeceras ausentes.
 */
class CloudflareInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val response = chain.proceed(chain.request())
        if (!isBrowserBlock(response)) return response

        response.close()
        val retry = chain.request().newBuilder()
            .header("User-Agent", TachiyomiRuntime.userAgent)
            .header(
                "Accept",
                "text/html,application/xhtml+xml,application/xml;q=0.9," +
                    "image/avif,image/webp,*/*;q=0.8",
            )
            .header("Accept-Language", "es-ES,es;q=0.9,en;q=0.8")
            .build()
        return chain.proceed(retry)
    }

    private fun isBrowserBlock(response: Response): Boolean {
        val status = response.code
        if (status != 403 && status != 429 && status != 503) return false
        val server = response.header("Server").orEmpty()
        return server.contains("cloudflare", ignoreCase = true) ||
            response.header("cf-mitigated") != null ||
            response.header("cf-ray") != null
    }
}

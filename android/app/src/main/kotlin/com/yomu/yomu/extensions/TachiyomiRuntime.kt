package com.yomu.yomu.extensions

import android.app.Application
import android.content.Context
import eu.kanade.tachiyomi.network.NetworkHelper
import kotlinx.serialization.json.Json
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.addSingleton

/**
 * Shared runtime services that extension sources expect the host app to provide.
 */
object TachiyomiRuntime {

    lateinit var appContext: Context
        private set

    var versionName: String = "1.0"
        private set

    var versionCode: Int = 1
        private set

    val network: NetworkHelper by lazy { NetworkHelper(appContext) }

    /**
     * Muchas fuentes rechazan el UA de la app o bloquean peticiones que no
     * parecen de un navegador. Usamos un UA móvil genérico y mantenemos
     * `versionName` sólo como dato informativo.
     */
    val userAgent: String
        get() = "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"

    fun init(context: Context, versionName: String, versionCode: Int) {
        val application = context.applicationContext as Application
        appContext = application
        this.versionName = versionName
        this.versionCode = versionCode
        Injekt.addSingleton<Application>(application)
        Injekt.addSingleton<Context>(application)
        Injekt.addSingleton(network)
        Injekt.addSingleton(network.client)
        Injekt.addSingleton(
            Json {
                ignoreUnknownKeys = true
                explicitNulls = false
            },
        )
    }
}

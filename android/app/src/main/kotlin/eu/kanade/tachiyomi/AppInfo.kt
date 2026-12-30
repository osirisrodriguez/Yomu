package eu.kanade.tachiyomi

import com.yomu.yomu.extensions.TachiyomiRuntime

@Suppress("Unused")
object AppInfo {
    fun getVersionCode(): Int = TachiyomiRuntime.versionCode

    fun getVersionName(): String = TachiyomiRuntime.versionName
}

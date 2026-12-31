package com.yomu.yomu

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import com.yomu.yomu.extensions.MihonExtensionHost
import com.yomu.yomu.extensions.TachiyomiRuntime
import com.yomu.yomu.local.LocalImportHost
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private lateinit var host: MihonExtensionHost
    private lateinit var localImportHost: LocalImportHost
    private var pendingInstall: MethodChannel.Result? = null
    private var pendingExport: MethodChannel.Result? = null
    private var pendingImport: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ensureRuntime()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureRuntime()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result -> handle(call, result) }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CONNECTIVITY_CHANNEL)
            .setStreamHandler(ConnectivityStream(applicationContext))
    }

    private fun ensureRuntime() {
        if (!::host.isInitialized) {
            TachiyomiRuntime.init(applicationContext, versionName(), versionCode())
            host = MihonExtensionHost(applicationContext)
        }
        if (!::localImportHost.isInitialized) {
            localImportHost = LocalImportHost(applicationContext)
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        ensureRuntime()
        try {
            when (call.method) {
                "listExtensions" -> async(result) { host.list() }
                "installExtension" -> pickApk(result)
                "installExtensionFromUrl" -> {
                    val url = call.argument<String>("url")
                        ?: throw IllegalArgumentException("url requerida")
                    async(result) { host.installFromUrl(url) }
                }
                "exportExtensions" -> pickExportFolder(result)
                "importFolder" -> pickImportFolder(result)
                "importFiles" -> pickImportFiles(result)
                "removeExtension" -> {
                    val pkgName = call.argument<String>("pkgName")
                        ?: throw IllegalArgumentException("pkgName requerido")
                    async(result) { host.remove(pkgName) }
                }
                "getFilters" -> {
                    val sourceId = call.argument<String>("sourceId")
                        ?: throw IllegalArgumentException("sourceId requerido")
                    async(result) { host.filters(sourceId) }
                }
                "search" -> {
                    val sourceId = call.argument<String>("sourceId")
                        ?: throw IllegalArgumentException("sourceId requerido")
                    val query = call.argument<String>("query").orEmpty()
                    val page = call.argument<Int>("page") ?: 1
                    val pageSize = call.argument<Int>("pageSize") ?: 20
                    val filters = filterSelections(call)
                    async(result) {
                        host.search(sourceId, query, page, pageSize, filters)
                    }
                }
                "getDetails" -> {
                    val mangaId = call.argument<String>("mangaId")
                        ?: throw IllegalArgumentException("mangaId requerido")
                    async(result) { host.details(mangaId) }
                }
                "getChapters" -> {
                    val mangaId = call.argument<String>("mangaId")
                        ?: throw IllegalArgumentException("mangaId requerido")
                    async(result) { host.chapters(mangaId) }
                }
                "getPages" -> {
                    val chapterId = call.argument<String>("chapterId")
                        ?: throw IllegalArgumentException("chapterId requerido")
                    async(result) { host.pages(chapterId) }
                }
                else -> result.notImplemented()
            }
        } catch (error: Throwable) {
            result.error("mihon_error", error.message ?: error.toString(), null)
        }
    }

    private fun filterSelections(call: MethodCall): List<Map<String, Any?>> {
        val raw = call.argument<List<Any?>>("filters") ?: return emptyList()
        return raw.mapNotNull { item ->
            val values = item as? Map<*, *> ?: return@mapNotNull null
            values.entries.associate { it.key.toString() to it.value }
        }
    }

    private fun pickApk(result: MethodChannel.Result) {
        if (pendingInstall != null) {
            result.error("busy", "Ya hay una selección de APK en curso.", null)
            return
        }
        pendingInstall = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivityForResult(intent, REQUEST_PICK_APK)
        } catch (error: Throwable) {
            pendingInstall = null
            result.error("mihon_error", error.message ?: error.toString(), null)
        }
    }

    private fun pickImportFolder(result: MethodChannel.Result) {
        if (pendingImport != null) {
            result.error("busy", "Ya hay una importación en curso.", null)
            return
        }
        pendingImport = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                startInTelegram(this)
            }
            startActivityForResult(intent, REQUEST_IMPORT_FOLDER)
        } catch (error: Throwable) {
            pendingImport = null
            result.error("mihon_error", error.message ?: error.toString(), null)
        }
    }

    private fun pickImportFiles(result: MethodChannel.Result) {
        if (pendingImport != null) {
            result.error("busy", "Ya hay una importación en curso.", null)
            return
        }
        pendingImport = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                // Los CBZ no tienen un tipo MIME fiable, así que no se filtra.
                type = "*/*"
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                startInTelegram(this)
            }
            startActivityForResult(intent, REQUEST_IMPORT_FILES)
        } catch (error: Throwable) {
            pendingImport = null
            result.error("mihon_error", error.message ?: error.toString(), null)
        }
    }

    /**
     * Abre el selector en `Download/Telegram`, donde Telegram guarda las
     * descargas. Si no existe, el sistema usa su ubicación habitual.
     */
    private fun startInTelegram(intent: Intent) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        intent.putExtra(
            DocumentsContract.EXTRA_INITIAL_URI,
            DocumentsContract.buildDocumentUri(
                "com.android.externalstorage.documents",
                "primary:Download/Telegram",
            ),
        )
    }

    private fun pickExportFolder(result: MethodChannel.Result) {
        if (pendingExport != null) {
            result.error("busy", "Ya hay una exportación en curso.", null)
            return
        }
        pendingExport = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
            startActivityForResult(intent, REQUEST_EXPORT_APKS)
        } catch (error: Throwable) {
            pendingExport = null
            result.error("mihon_error", error.message ?: error.toString(), null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_PICK_APK) {
            val result = pendingInstall ?: return
            pendingInstall = null
            val uri: Uri? = if (resultCode == RESULT_OK) data?.data else null
            if (uri == null) {
                result.success(emptyList<Any>())
                return
            }
            async(result) { host.install(uri) }
            return
        }
        if (requestCode == REQUEST_EXPORT_APKS) {
            val result = pendingExport ?: return
            pendingExport = null
            val uri: Uri? = if (resultCode == RESULT_OK) data?.data else null
            if (uri == null) {
                result.success(-1)
                return
            }
            val flags = data?.flags?.and(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            ) ?: 0
            if (flags != 0) {
                runCatching {
                    contentResolver.takePersistableUriPermission(uri, flags)
                }
            }
            async(result) { host.exportTo(uri) }
            return
        }
        if (requestCode == REQUEST_IMPORT_FILES) {
            val result = pendingImport ?: return
            pendingImport = null
            val clip = data?.clipData
            val uris = when {
                resultCode != RESULT_OK -> emptyList()
                clip != null -> (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
                else -> listOfNotNull(data?.data)
            }
            if (uris.isEmpty()) {
                result.success(null)
                return
            }
            async(result) { localImportHost.importFiles(uris) }
            return
        }
        if (requestCode == REQUEST_IMPORT_FOLDER) {
            val result = pendingImport ?: return
            pendingImport = null
            val uri: Uri? = if (resultCode == RESULT_OK) data?.data else null
            if (uri == null) {
                result.success(null)
                return
            }
            async(result) { localImportHost.importTree(uri) }
            return
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun async(result: MethodChannel.Result, block: suspend () -> Any?) {
        scope.launch {
            try {
                val value = withContext(Dispatchers.IO) { block() }
                result.success(value)
            } catch (error: Throwable) {
                result.error("mihon_error", error.message ?: error.toString(), null)
            }
        }
    }

    private fun versionName(): String = try {
        packageManager.getPackageInfo(packageName, 0).versionName.orEmpty()
    } catch (_: Throwable) {
        "1.0"
    }

    private fun versionCode(): Int = try {
        packageManager.getPackageInfo(packageName, 0).versionCode
    } catch (_: Throwable) {
        1
    }

    override fun onDestroy() {
        // Si la actividad muere mientras el selector del sistema está abierto
        // la respuesta nunca llega; completamos los pendientes para que Dart
        // no quede esperando para siempre.
        pendingInstall?.let { result ->
            runCatching {
                result.error(
                    "cancelled",
                    "La actividad se cerró antes de completar la instalación.",
                    null,
                )
            }
        }
        pendingExport?.let { result ->
            runCatching {
                result.error(
                    "cancelled",
                    "La actividad se cerró antes de completar la exportación.",
                    null,
                )
            }
        }
        pendingImport?.let { result ->
            runCatching {
                result.error(
                    "cancelled",
                    "La actividad se cerró antes de completar la importación.",
                    null,
                )
            }
        }
        pendingInstall = null
        pendingExport = null
        pendingImport = null
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "com.yomu.yomu/mihon"
        private const val CONNECTIVITY_CHANNEL = "com.yomu.yomu/connectivity"
        private const val REQUEST_PICK_APK = 0x4D48
        private const val REQUEST_EXPORT_APKS = 0x4D49
        private const val REQUEST_IMPORT_FOLDER = 0x4D4A
        private const val REQUEST_IMPORT_FILES = 0x4D4B
    }
}

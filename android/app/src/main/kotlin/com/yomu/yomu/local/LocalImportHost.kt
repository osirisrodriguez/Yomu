package com.yomu.yomu.local

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File
import java.io.IOException

/**
 * Copia una carpeta elegida con el selector SAF del sistema al almacenamiento
 * privado de la app. Así Dart puede leer las imágenes con File sin depender de
 * permisos de almacenamiento ni de rutas externas.
 */
class LocalImportHost(private val context: Context) {

    fun importTree(treeUri: Uri): Map<String, Any> {
        val rootDocumentId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootName = queryDisplayName(
            DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocumentId),
        ) ?: "importados"
        return import(rootName) { destination, stats ->
            copyChildren(treeUri, rootDocumentId, destination, stats)
        }
    }

    /** Importa sólo los archivos elegidos, sin copiar el resto de su carpeta. */
    fun importFiles(uris: List<Uri>): Map<String, Any> = import("") { destination, stats ->
        for (uri in uris) {
            val name = queryDisplayName(uri) ?: continue
            importDocument(uri, name, context.contentResolver.getType(uri), destination, stats)
        }
    }

    private fun import(name: String, copy: (File, Stats) -> Unit): Map<String, Any> {
        val destination = File(
            context.filesDir,
            "local_imports/${System.currentTimeMillis()}_${sanitize(name)}",
        )
        if (!destination.mkdirs() && !destination.exists()) {
            throw IllegalStateException("No se pudo crear la carpeta de importación.")
        }
        val stats = Stats()
        try {
            copy(destination, stats)
        } catch (error: Throwable) {
            // Sin esto, una copia interrumpida ocuparía espacio para siempre.
            destination.deleteRecursively()
            throw error
        }
        return mapOf(
            "path" to destination.absolutePath,
            "name" to name,
            "fileCount" to stats.files,
            "bytes" to stats.bytes,
            "skipped" to stats.skipped,
        )
    }

    /**
     * Copia un archivo compatible. Los PDF se convierten en una carpeta de
     * imágenes con su mismo nombre, que después se trata como un capítulo.
     */
    private fun importDocument(
        uri: Uri,
        displayName: String,
        mimeType: String?,
        destination: File,
        stats: Stats,
    ) {
        val name = sanitize(displayName)
        val extension = name.substringAfterLast('.', "").lowercase()
        if (extension == "pdf" || mimeType == "application/pdf") {
            val baseName = if (extension == "pdf") name.dropLast(4) else name
            val target = uniqueTarget(destination, sanitize(baseName))
            try {
                val pages = PdfPageExtractor(context).extract(uri, target)
                stats.files += pages
                stats.bytes += target.listFiles()?.sumOf { it.length() } ?: 0L
            } catch (error: Exception) {
                // Dañado o con contraseña: no debe impedir importar los demás.
                target.deleteRecursively()
                if (error is IOException && context.filesDir.usableSpace < MIN_FREE_BYTES) {
                    throw IOException("No hay espacio suficiente para importar los PDF.")
                }
                stats.skipped += displayName
            }
            return
        }
        // Carpetas como la de Telegram mezclan vídeos y otros documentos.
        if (extension !in SUPPORTED_EXTENSIONS) return
        val target = uniqueTarget(destination, name)
        context.contentResolver.openInputStream(uri)?.use { input ->
            target.outputStream().use { output -> input.copyTo(output) }
        } ?: return
        stats.files += 1
        stats.bytes += target.length()
    }

    private fun copyChildren(
        treeUri: Uri,
        parentDocumentId: String,
        destination: File,
        stats: Stats,
    ) {
        val childrenUri =
            DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocumentId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )

        context.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)

            while (cursor.moveToNext()) {
                val documentId = cursor.getString(idIndex) ?: continue
                val displayName = cursor.getString(nameIndex) ?: continue
                val mimeType = cursor.getString(mimeIndex)

                if (mimeType == DocumentsContract.Document.MIME_TYPE_DIR) {
                    val target = uniqueTarget(destination, sanitize(displayName))
                    if (!target.mkdirs() && !target.exists()) continue
                    copyChildren(treeUri, documentId, target, stats)
                } else {
                    val documentUri =
                        DocumentsContract.buildDocumentUriUsingTree(treeUri, documentId)
                    importDocument(documentUri, displayName, mimeType, destination, stats)
                }
            }
        }
    }

    private fun queryDisplayName(documentUri: Uri): String? {
        val projection = arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
        context.contentResolver.query(documentUri, projection, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                return cursor.getString(0)
            }
        }
        return null
    }

    private fun uniqueTarget(destination: File, name: String): File {
        var candidate = File(destination, name)
        if (!candidate.exists()) return candidate

        val extension = candidate.extension
        val base = candidate.nameWithoutExtension
        var index = 1
        while (candidate.exists()) {
            val suffix = if (extension.isBlank()) "" else ".$extension"
            candidate = File(destination, "${base}_$index$suffix")
            index += 1
        }
        return candidate
    }

    private fun sanitize(value: String): String {
        val cleaned = value
            .replace(Regex("""[\\/:*?"<>|]"""), "_")
            .trim()
            .trimEnd('.')
        return if (cleaned.isBlank() || cleaned == "." || cleaned == "..") {
            "archivo"
        } else {
            cleaned
        }
    }

    private class Stats(
        var files: Int = 0,
        var bytes: Long = 0,
        val skipped: MutableList<String> = mutableListOf(),
    )

    private companion object {
        const val MIN_FREE_BYTES = 50L * 1024 * 1024

        val SUPPORTED_EXTENSIONS = setOf(
            "jpg", "jpeg", "png", "webp", "gif", "bmp", "wbmp", "jfif", "cbz", "zip",
        )
    }
}

package com.yomu.yomu.local

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File

/**
 * Copia una carpeta elegida con el selector SAF del sistema al almacenamiento
 * privado de la app. Así Dart puede leer las imágenes con File sin depender de
 * permisos de almacenamiento ni de rutas externas.
 */
class LocalImportHost(private val context: Context) {

    fun importTree(treeUri: Uri): Map<String, Any> {
        val rootDocumentId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootName = queryDisplayName(treeUri, rootDocumentId) ?: "importados"
        val destination = File(
            context.filesDir,
            "local_imports/${System.currentTimeMillis()}_${sanitize(rootName)}",
        )
        if (!destination.mkdirs() && !destination.exists()) {
            throw IllegalStateException("No se pudo crear la carpeta de importación.")
        }

        val stats = Stats()
        copyChildren(treeUri, rootDocumentId, destination, stats)
        return mapOf(
            "path" to destination.absolutePath,
            "name" to rootName,
            "fileCount" to stats.files,
            "bytes" to stats.bytes,
        )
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
            DocumentsContract.Document.COLUMN_SIZE,
        )

        context.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val sizeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)

            while (cursor.moveToNext()) {
                val documentId = cursor.getString(idIndex) ?: continue
                val displayName = cursor.getString(nameIndex) ?: continue
                val mimeType = cursor.getString(mimeIndex)
                val declaredSize = if (sizeIndex >= 0) cursor.getLong(sizeIndex) else 0L
                val target = uniqueTarget(destination, sanitize(displayName))

                if (mimeType == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (!target.mkdirs() && !target.exists()) continue
                    copyChildren(treeUri, documentId, target, stats)
                } else {
                    val documentUri =
                        DocumentsContract.buildDocumentUriUsingTree(treeUri, documentId)
                    context.contentResolver.openInputStream(documentUri)?.use { input ->
                        target.outputStream().use { output -> input.copyTo(output) }
                    } ?: continue
                    stats.files += 1
                    stats.bytes += if (declaredSize > 0) declaredSize else target.length()
                }
            }
        }
    }

    private fun queryDisplayName(treeUri: Uri, documentId: String): String? {
        val documentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, documentId)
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
    )
}

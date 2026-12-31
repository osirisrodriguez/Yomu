package com.yomu.yomu.local

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.IOException
import kotlin.math.ceil
import kotlin.math.min

/** Convierte las páginas de un PDF en imágenes JPEG numeradas. */
class PdfPageExtractor(private val context: Context) {

    /** Devuelve cuántas imágenes escribió en [target]. */
    fun extract(uri: Uri, target: File): Int {
        // PdfRenderer necesita acceso aleatorio y no todos los proveedores de
        // documentos lo ofrecen, así que se trabaja sobre una copia temporal.
        val copy = File.createTempFile("import-", ".pdf", context.cacheDir)
        try {
            context.contentResolver.openInputStream(uri)?.use { input ->
                copy.outputStream().use { output -> input.copyTo(output) }
            } ?: throw IOException("No se pudo leer el PDF.")
            if (!target.mkdirs() && !target.exists()) {
                throw IOException("No se pudo crear la carpeta del PDF.")
            }
            return ParcelFileDescriptor.open(copy, ParcelFileDescriptor.MODE_READ_ONLY)
                .use { descriptor -> PdfRenderer(descriptor).use { render(it, target) } }
        } finally {
            copy.delete()
        }
    }

    private fun render(renderer: PdfRenderer, target: File): Int {
        var written = 0
        for (index in 0 until renderer.pageCount) {
            renderer.openPage(index).use { page ->
                val scale = PAGE_WIDTH.toFloat() / page.width.coerceAtLeast(1)
                val height = ceil(page.height * scale).toInt().coerceAtLeast(1)
                // Las tiras largas de webtoon se dividen para no agotar la memoria.
                var top = 0
                while (top < height) {
                    val sliceHeight = min(MAX_SLICE_HEIGHT, height - top)
                    val bitmap =
                        Bitmap.createBitmap(PAGE_WIDTH, sliceHeight, Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        val matrix = Matrix().apply {
                            setScale(scale, scale)
                            postTranslate(0f, -top.toFloat())
                        }
                        page.render(bitmap, null, matrix, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        File(target, "%05d.jpg".format(java.util.Locale.ROOT, written))
                            .outputStream().buffered().use { output ->
                                if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 88, output)) {
                                    throw IOException("No se pudo guardar la página.")
                                }
                            }
                    } finally {
                        bitmap.recycle()
                    }
                    written++
                    top += sliceHeight
                }
            }
        }
        return written
    }

    private companion object {
        const val PAGE_WIDTH = 1440
        const val MAX_SLICE_HEIGHT = 4096
    }
}

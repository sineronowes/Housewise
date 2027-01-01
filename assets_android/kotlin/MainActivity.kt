package com.brightpathapps.housewise

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Reads text from photos and PDF files on the phone (nothing is uploaded). */
class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var scanResult: MethodChannel.Result? = null
    private val scanRequest = 7301
    private val maxPages = 30

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "housewise/scan")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "image" -> run(result) { readImage(call.argument<String>("path")!!) }
                    "pdf" -> run(result) {
                        readPdf(call.argument<String>("path")!!, call.argument<String>("preview"))
                    }
                    "document" -> scanDocument(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun run(result: MethodChannel.Result, work: () -> Any) {
        worker.execute {
            try {
                val out = work()
                main.post { result.success(out) }
            } catch (e: SecurityException) {
                main.post { result.error("locked", e.message, null) }
            } catch (e: Throwable) {
                main.post { result.error("failed", e.message, null) }
            }
        }
    }

    private fun recognize(r: TextRecognizer, image: InputImage): List<Map<String, Any>> {
        val text = Tasks.await(r.process(image))
        val out = ArrayList<Map<String, Any>>()
        for (block in text.textBlocks) {
            for (line in block.lines) {
                val b = line.boundingBox ?: continue
                out.add(
                    mapOf(
                        "t" to line.text, "l" to b.left, "y" to b.top,
                        "r" to b.right, "b" to b.bottom
                    )
                )
            }
        }
        return out
    }

    /** One page of lines. */
    private fun readImage(path: String): List<List<Map<String, Any>>> {
        val r = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            return listOf(recognize(r, InputImage.fromFilePath(this, Uri.fromFile(File(path)))))
        } finally {
            r.close()
        }
    }

    /** Draws each PDF page as a picture and reads it. The first page can be saved as a JPEG. */
    private fun readPdf(path: String, preview: String?): List<List<Map<String, Any>>> {
        val fd = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
        val r = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            val pdf = PdfRenderer(fd)
            try {
                val pages = ArrayList<List<Map<String, Any>>>()
                for (i in 0 until minOf(pdf.pageCount, maxPages)) {
                    val page = pdf.openPage(i)
                    val width = 2000
                    val height = (width.toLong() * page.height / maxOf(page.width, 1))
                        .toInt().coerceIn(1, 4000)
                    val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    bmp.eraseColor(Color.WHITE)
                    page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    page.close()
                    pages.add(recognize(r, InputImage.fromBitmap(bmp, 0)))
                    if (i == 0 && preview != null) {
                        File(preview).outputStream().use {
                            bmp.compress(Bitmap.CompressFormat.JPEG, 75, it)
                        }
                    }
                    bmp.recycle()
                }
                return pages
            } finally {
                pdf.close()
            }
        } finally {
            r.close()
            fd.close()
        }
    }

    /** Google's document camera: finds the edges, straightens and crops the page. */
    private fun scanDocument(result: MethodChannel.Result) {
        if (scanResult != null) {
            result.error("busy", null, null)
            return
        }
        scanResult = result
        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(false)
            .setPageLimit(1)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            .build()
        GmsDocumentScanning.getClient(options).getStartScanIntent(this)
            .addOnSuccessListener { sender ->
                try {
                    startIntentSenderForResult(sender, scanRequest, null, 0, 0, 0)
                } catch (e: Exception) {
                    finishScan(null, e.message)
                }
            }
            .addOnFailureListener { finishScan(null, it.message) }
    }

    private fun finishScan(path: String?, error: String?) {
        val r = scanResult ?: return
        scanResult = null
        if (error != null) r.error("unavailable", error, null) else r.success(path)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != scanRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val uri = if (resultCode == Activity.RESULT_OK) {
            GmsDocumentScanningResult.fromActivityResultIntent(data)?.pages?.firstOrNull()?.imageUri
        } else null
        if (uri == null) {
            finishScan(null, null)
            return
        }
        try {
            val out = File(cacheDir, "scan_${System.currentTimeMillis()}.jpg")
            contentResolver.openInputStream(uri)!!.use { i -> out.outputStream().use { i.copyTo(it) } }
            finishScan(out.absolutePath, null)
        } catch (e: Exception) {
            finishScan(null, e.message)
        }
    }
}

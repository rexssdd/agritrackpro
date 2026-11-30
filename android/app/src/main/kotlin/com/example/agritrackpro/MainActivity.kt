package com.example.agritrackpro

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private val saveRequest = 7012

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "agritrack_pro/files")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveFile" && call.method != "saveImage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType")
                if (bytes == null || bytes.isEmpty() || fileName == null || mimeType == null) {
                    result.error("invalid-file", "The file is empty or invalid.", null)
                } else if (call.method == "saveImage" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                        put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                        put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/AgriTrackPro")
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                    val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    try {
                        checkNotNull(uri) { "Cannot create image in gallery." }
                        val output = checkNotNull(contentResolver.openOutputStream(uri))
                        output.use { it.write(bytes) }
                        values.clear()
                        values.put(MediaStore.Images.Media.IS_PENDING, 0)
                        contentResolver.update(uri, values, null, null)
                        result.success(uri.toString())
                    } catch (error: Exception) {
                        if (uri != null) contentResolver.delete(uri, null, null)
                        result.error("save-failed", error.message, null)
                    }
                } else if (pendingResult != null) {
                    result.error("save-busy", "Finish saving the current file first.", null)
                } else {
                    pendingResult = result
                    pendingBytes = bytes
                    try {
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }, saveRequest)
                    } catch (error: Exception) {
                        pendingResult = null
                        pendingBytes = null
                        result.error("save-failed", error.message, null)
                    }
                }
            }
    }

    @Deprecated("Required for the Android document picker result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != saveRequest) return
        val result = pendingResult ?: return
        val bytes = pendingBytes
        pendingResult = null
        pendingBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            result.success(null)
            return
        }
        try {
            checkNotNull(contentResolver.openOutputStream(uri)).use { it.write(bytes) }
            result.success(uri.toString())
        } catch (error: Exception) {
            result.error("save-failed", error.message, null)
        }
    }
}

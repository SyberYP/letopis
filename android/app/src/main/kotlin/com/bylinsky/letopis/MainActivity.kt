package com.bylinsky.letopis

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import android.view.WindowManager
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth (biometric prompt).
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "letopis/secure").setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    // FLAG_SECURE blocks screenshots and blanks the app in the recent apps list.
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                "videoThumbnail" -> {
                    val name = call.arguments as? String
                    if (name == null || !Regex("circle-[a-f0-9-]{36}[.][a-z0-9]{1,10}").matches(name)) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val file = File(File(cacheDir, "letopis_open"), name)
                    thread {
                        val jpeg = runCatching { thumbnail(file) }.getOrNull()
                        runOnUiThread { result.success(jpeg) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // Return the frame in memory. Dart encrypts it like a photo thumbnail.
    private fun thumbnail(file: File): ByteArray? {
        if (Build.VERSION.SDK_INT < 27) return null
        val video = MediaMetadataRetriever()
        try {
            video.setDataSource(file.absolutePath)
            val frame = video.getScaledFrameAtTime(
                0L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 480, 480
            ) ?: return null
            try {
                val out = ByteArrayOutputStream()
                return if (frame.compress(Bitmap.CompressFormat.JPEG, 80, out)) out.toByteArray() else null
            } finally {
                frame.recycle()
            }
        } finally {
            video.release()
        }
    }
}

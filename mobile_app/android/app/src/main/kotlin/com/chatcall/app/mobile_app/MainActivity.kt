package com.chatcall.app.mobile_app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val shareChannelName = "com.chatcall.app/share"
    private var shareChannel: MethodChannel? = null
    private var pendingShare: Map<String, Any?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
        shareChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialShared") {
                result.success(pendingShare)
                pendingShare = null
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleShareIntent(intent, notifyLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent, notifyLive = true)
    }

    private fun handleShareIntent(intent: Intent?, notifyLive: Boolean) {
        if (intent == null) return
        val action = intent.action
        val type = intent.type ?: return

        var payload: Map<String, Any?>? = null

        if (action == Intent.ACTION_SEND && type.startsWith("text/")) {
            val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!sharedText.isNullOrBlank()) {
                payload = mapOf(
                    "type" to "text",
                    "text" to sharedText
                )
            }
        } else if (action == Intent.ACTION_SEND && type.startsWith("image/")) {
            val uri = getParcelableUri(intent, Intent.EXTRA_STREAM)
            if (uri != null) {
                val path = copyUriToCache(uri, 0)
                if (path != null) {
                    payload = mapOf(
                        "type" to "images",
                        "paths" to listOf(path)
                    )
                }
            }
        } else if (action == Intent.ACTION_SEND_MULTIPLE && type.startsWith("image/")) {
            val uris = getParcelableUriList(intent, Intent.EXTRA_STREAM)
            val paths = uris.mapIndexedNotNull { idx, uri -> copyUriToCache(uri, idx) }
            if (paths.isNotEmpty()) {
                payload = mapOf(
                    "type" to "images",
                    "paths" to paths
                )
            }
        }

        if (payload != null) {
            if (notifyLive && shareChannel != null) {
                shareChannel?.invokeMethod("onShared", payload)
            } else {
                pendingShare = payload
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun getParcelableUri(intent: Intent, key: String): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(key, Uri::class.java)
        } else {
            intent.getParcelableExtra(key)
        }
    }

    @Suppress("DEPRECATION")
    private fun getParcelableUriList(intent: Intent, key: String): List<Uri> {
        val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(key, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(key)
        }
        return list ?: emptyList()
    }

    private fun copyUriToCache(uri: Uri, index: Int): String? {
        return try {
            val mimeType = contentResolver.getType(uri)
            val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType) ?: "jpg"
            val outFile = File(cacheDir, "shared_${System.currentTimeMillis()}_$index.$ext")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            }
            outFile.absolutePath
        } catch (e: Exception) {
            null
        }
    }
}

package com.chatcall.app.mobile_app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.webkit.MimeTypeMap
import android.widget.FrameLayout
import android.widget.MediaController
import android.widget.VideoView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.io.FileOutputStream

class NativeVideoPlatformView(
    context: Context,
    creationParams: Map<String, Any?>?
) : PlatformView {
    private val container: FrameLayout = FrameLayout(context)
    private val videoView: VideoView = VideoView(context)

    init {
        val url = creationParams?.get("url") as? String ?: ""
        val layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
            Gravity.CENTER
        )
        videoView.layoutParams = layoutParams

        val mediaController = MediaController(context)
        mediaController.setAnchorView(videoView)
        videoView.setMediaController(mediaController)

        if (url.isNotEmpty()) {
            videoView.setVideoURI(Uri.parse(url))
            videoView.setOnPreparedListener { mp ->
                mp.isLooping = false
                videoView.start()
            }
        }

        container.addView(videoView)
    }

    override fun getView(): View = container

    override fun dispose() {
        videoView.stopPlayback()
    }
}

class NativeVideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val creationParams = args as? Map<String, Any?>
        return NativeVideoPlatformView(context, creationParams)
    }
}

class MainActivity : FlutterActivity() {
    private val shareChannelName = "com.chatcall.app/share"
    private val privateCameraRequestCode = 9001
    private var shareChannel: MethodChannel? = null
    private var pendingShare: Map<String, Any?>? = null
    private var pendingCameraResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register native Android VideoView PlatformView
        flutterEngine
            .platformViewsController
            .registry
            .registerViewFactory("com.chatcall.app/native_video_view", NativeVideoViewFactory())

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
        shareChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialShared" -> {
                    result.success(pendingShare)
                    pendingShare = null
                }
                "getPrivateCameraDir" -> {
                    val dir = File(cacheDir, "private_camera")
                    if (!dir.exists()) dir.mkdirs()
                    val noMedia = File(dir, ".nomedia")
                    if (!noMedia.exists()) noMedia.createNewFile()
                    result.success(dir.absolutePath)
                }
                "openPrivateCamera" -> {
                    if (pendingCameraResult != null) {
                        result.error("CAMERA_BUSY", "Camera is already open", null)
                        return@setMethodCallHandler
                    }
                    pendingCameraResult = result
                    val videoMode = call.argument<Boolean>("videoMode") ?: false
                    val viewOnce = call.argument<Boolean>("viewOnce") ?: false
                    val cameraIntent = Intent(this, PrivateCameraActivity::class.java).apply {
                        putExtra(PrivateCameraActivity.EXTRA_VIDEO_MODE, videoMode)
                        putExtra(PrivateCameraActivity.EXTRA_VIEW_ONCE, viewOnce)
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(cameraIntent, privateCameraRequestCode)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == privateCameraRequestCode) {
            val cb = pendingCameraResult
            pendingCameraResult = null
            if (cb != null) {
                if (resultCode == RESULT_OK && data != null) {
                    val path = data.getStringExtra(PrivateCameraActivity.RESULT_PATH)
                    val mediaType = data.getStringExtra(PrivateCameraActivity.RESULT_MEDIA_TYPE) ?: "IMAGE"
                    val isViewOnce = data.getBooleanExtra(PrivateCameraActivity.RESULT_VIEW_ONCE, false)
                    if (path != null) {
                        cb.success(
                            mapOf(
                                "path" to path,
                                "mediaType" to mediaType,
                                "isViewOnce" to isViewOnce
                            )
                        )
                    } else {
                        cb.success(null)
                    }
                } else {
                    cb.success(null)
                }
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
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
                val path = copyUriToCache(uri, 0, "jpg")
                if (path != null) {
                    payload = mapOf(
                        "type" to "images",
                        "paths" to listOf(path)
                    )
                }
            }
        } else if (action == Intent.ACTION_SEND_MULTIPLE && type.startsWith("image/")) {
            val uris = getParcelableUriList(intent, Intent.EXTRA_STREAM)
            val paths = uris.mapIndexedNotNull { idx, uri -> copyUriToCache(uri, idx, "jpg") }
            if (paths.isNotEmpty()) {
                payload = mapOf(
                    "type" to "images",
                    "paths" to paths
                )
            }
        } else if (action == Intent.ACTION_SEND && type.startsWith("video/")) {
            val uri = getParcelableUri(intent, Intent.EXTRA_STREAM)
            if (uri != null) {
                val path = copyUriToCache(uri, 0, "mp4")
                if (path != null) {
                    payload = mapOf(
                        "type" to "video",
                        "paths" to listOf(path)
                    )
                }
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

    private fun copyUriToCache(uri: Uri, index: Int, fallbackExt: String): String? {
        return try {
            val mimeType = contentResolver.getType(uri)
            val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType) ?: fallbackExt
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

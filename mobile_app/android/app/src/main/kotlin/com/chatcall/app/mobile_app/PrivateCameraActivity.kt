package com.chatcall.app.mobile_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.ImageFormat
import android.graphics.SurfaceTexture
import android.hardware.camera2.*
import android.media.ImageReader
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.util.Size
import android.view.Gravity
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit

class PrivateCameraActivity : Activity() {
    companion object {
        const val EXTRA_VIDEO_MODE = "videoMode"
        const val EXTRA_VIEW_ONCE = "viewOnce"
        const val RESULT_PATH = "path"
        const val RESULT_MEDIA_TYPE = "mediaType"
        const val RESULT_VIEW_ONCE = "isViewOnce"
        private const val REQUEST_PERMISSIONS = 1001
    }

    private lateinit var textureView: TextureView
    private lateinit var statusText: TextView
    private lateinit var viewOnceBtn: TextView
    private lateinit var photoTab: TextView
    private lateinit var videoTab: TextView
    private lateinit var shutterBtn: TextView
    private lateinit var flipBtn: TextView
    private lateinit var modeBar: LinearLayout
    private lateinit var reviewContainer: FrameLayout
    private lateinit var reviewImage: ImageView
    private lateinit var reviewSendBtn: Button

    private var isVideoMode = false
    private var isViewOnce = false
    private var isFrontCamera = false
    private var isRecording = false

    private var cameraId: String = "0"
    private var sensorOrientation = 90
    private var previewSize = Size(1280, 720)
    private var videoSize = Size(1280, 720)

    private var cameraDevice: CameraDevice? = null
    private var captureSession: CameraCaptureSession? = null
    private var imageReader: ImageReader? = null
    private var mediaRecorder: MediaRecorder? = null
    private val cameraLock = Semaphore(1)

    private var backgroundThread: HandlerThread? = null
    private var backgroundHandler: Handler? = null

    private var capturedPhotoPath: String? = null
    private var currentVideoPath: String? = null
    private var recordSeconds = 0
    private val uiHandler by lazy { Handler(mainLooper) }
    private val timerRunnable = object : Runnable {
        override fun run() {
            if (isRecording) {
                recordSeconds++
                val m = (recordSeconds / 60).toString().padStart(2, '0')
                val s = (recordSeconds % 60).toString().padStart(2, '0')
                statusText.text = "REC $m:$s"
                uiHandler.postDelayed(this, 1000)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        isVideoMode = intent.getBooleanExtra(EXTRA_VIDEO_MODE, false)
        isViewOnce = intent.getBooleanExtra(EXTRA_VIEW_ONCE, false)

        buildUi()
        updateUiState()

        if (!hasRequiredPermissions()) {
            requestRequiredPermissions()
        }
    }

    private fun buildUi() {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
        }

        textureView = TextureView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        root.addView(textureView)

        // Top bar
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(24, 36, 24, 16)
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
        }

        val closeBtn = TextView(this).apply {
            text = "✕"
            textSize = 22f
            setTextColor(Color.WHITE)
            setPadding(24, 12, 24, 12)
            setBackgroundColor(0x88000000.toInt())
            setOnClickListener { finishCanceled() }
        }
        topBar.addView(closeBtn)

        statusText = TextView(this).apply {
            text = "Private • No Gallery"
            textSize = 13f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(24, 10, 24, 10)
            setBackgroundColor(0x88000000.toInt())
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginStart = 16
                marginEnd = 16
            }
        }
        topBar.addView(statusText)

        viewOnceBtn = TextView(this).apply {
            text = "1x"
            textSize = 15f
            setPadding(20, 12, 20, 12)
            setBackgroundColor(0x88000000.toInt())
            setOnClickListener {
                isViewOnce = !isViewOnce
                updateUiState()
            }
        }
        topBar.addView(viewOnceBtn)

        flipBtn = TextView(this).apply {
            text = "🔄"
            textSize = 18f
            setTextColor(Color.WHITE)
            setPadding(20, 10, 20, 10)
            setBackgroundColor(0x88000000.toInt())
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { marginStart = 10 }
            setOnClickListener {
                if (!isRecording) {
                    isFrontCamera = !isFrontCamera
                    reopenCamera()
                }
            }
        }
        topBar.addView(flipBtn)
        root.addView(topBar)

        // Bottom controls
        val bottomContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(24, 16, 24, 48)
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM
            )
        }

        modeBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setBackgroundColor(0x99111827.toInt())
            setPadding(8, 8, 8, 8)
        }
        photoTab = TextView(this).apply {
            text = "PHOTO"
            textSize = 14f
            setPadding(32, 12, 32, 12)
            setOnClickListener {
                if (!isRecording && isVideoMode) {
                    isVideoMode = false
                    updateUiState()
                }
            }
        }
        videoTab = TextView(this).apply {
            text = "VIDEO"
            textSize = 14f
            setPadding(32, 12, 32, 12)
            setOnClickListener {
                if (!isRecording && !isVideoMode) {
                    isVideoMode = true
                    updateUiState()
                }
            }
        }
        modeBar.addView(photoTab)
        modeBar.addView(videoTab)
        bottomContainer.addView(modeBar)

        shutterBtn = TextView(this).apply {
            gravity = Gravity.CENTER
            textSize = 16f
            setTextColor(Color.WHITE)
            layoutParams = LinearLayout.LayoutParams(180, 180).apply {
                topMargin = 24
            }
            setOnClickListener {
                if (isVideoMode) {
                    if (isRecording) stopVideoRecording() else startVideoRecording()
                } else {
                    takePhoto()
                }
            }
        }
        bottomContainer.addView(shutterBtn)
        root.addView(bottomContainer)

        // Review overlay for captured photo
        reviewContainer = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        reviewImage = ImageView(this).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        reviewContainer.addView(reviewImage)

        val reviewActions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setBackgroundColor(0xAA000000.toInt())
            setPadding(32, 24, 32, 48)
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM
            )
        }
        val retakeBtn = Button(this).apply {
            text = "Retake"
            setOnClickListener {
                capturedPhotoPath?.let { File(it).delete() }
                capturedPhotoPath = null
                reviewContainer.visibility = View.GONE
            }
        }
        reviewSendBtn = Button(this).apply {
            text = "Send Photo"
            setBackgroundColor(0xFF6366F1.toInt())
            setTextColor(Color.WHITE)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { marginStart = 32 }
            setOnClickListener {
                capturedPhotoPath?.let { path ->
                    finishWithMedia(path, "IMAGE")
                }
            }
        }
        reviewActions.addView(retakeBtn)
        reviewActions.addView(reviewSendBtn)
        reviewContainer.addView(reviewActions)
        root.addView(reviewContainer)

        setContentView(root)
    }

    private fun updateUiState() {
        viewOnceBtn.setTextColor(if (isViewOnce) 0xFFFBBF24.toInt() else Color.LTGRAY)
        photoTab.setTextColor(if (!isVideoMode) Color.BLACK else Color.WHITE)
        photoTab.setBackgroundColor(if (!isVideoMode) Color.WHITE else Color.TRANSPARENT)
        videoTab.setTextColor(if (isVideoMode) Color.BLACK else Color.WHITE)
        videoTab.setBackgroundColor(if (isVideoMode) Color.WHITE else Color.TRANSPARENT)
        modeBar.visibility = if (isRecording) View.INVISIBLE else View.VISIBLE

        if (isVideoMode) {
            shutterBtn.text = if (isRecording) "STOP" else "REC"
            shutterBtn.setBackgroundColor(if (isRecording) 0xFFDC2626.toInt() else 0xFFEF4444.toInt())
            if (!isRecording) {
                statusText.text = "Private Video • No Gallery"
                statusText.setBackgroundColor(0x88000000.toInt())
            } else {
                statusText.setBackgroundColor(0xCCDC2626.toInt())
            }
        } else {
            shutterBtn.text = "SNAP"
            shutterBtn.setTextColor(Color.BLACK)
            shutterBtn.setBackgroundColor(Color.WHITE)
            statusText.text = "Private Photo • No Gallery"
            statusText.setBackgroundColor(0x88000000.toInt())
        }
        reviewSendBtn.text = if (isViewOnce) "Send View Once" else "Send Photo"
    }

    private fun hasRequiredPermissions(): Boolean {
        val cam = ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        val mic = ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        return cam && mic
    }

    private fun requestRequiredPermissions() {
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO),
            REQUEST_PERMISSIONS
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_PERMISSIONS) {
            val camGranted = ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
                PackageManager.PERMISSION_GRANTED
            if (!camGranted) {
                Toast.makeText(this, "Camera permission is required", Toast.LENGTH_SHORT).show()
                finishCanceled()
            } else if (textureView.isAvailable) {
                openCamera(textureView.width, textureView.height)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        startBackgroundThread()
        if (textureView.isAvailable) {
            if (hasRequiredPermissions()) {
                openCamera(textureView.width, textureView.height)
            }
        } else {
            textureView.surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                override fun onSurfaceTextureAvailable(surface: SurfaceTexture, w: Int, h: Int) {
                    if (ContextCompat.checkSelfPermission(
                            this@PrivateCameraActivity,
                            Manifest.permission.CAMERA
                        ) == PackageManager.PERMISSION_GRANTED
                    ) {
                        openCamera(w, h)
                    }
                }

                override fun onSurfaceTextureSizeChanged(s: SurfaceTexture, w: Int, h: Int) {}
                override fun onSurfaceTextureDestroyed(s: SurfaceTexture): Boolean = true
                override fun onSurfaceTextureUpdated(s: SurfaceTexture) {}
            }
        }
    }

    override fun onPause() {
        if (isRecording) {
            stopVideoRecording(cancel = true)
        }
        closeCamera()
        stopBackgroundThread()
        super.onPause()
    }

    private fun startBackgroundThread() {
        backgroundThread = HandlerThread("PrivateCameraBg").also { it.start() }
        backgroundHandler = Handler(backgroundThread!!.looper)
    }

    private fun stopBackgroundThread() {
        backgroundThread?.quitSafely()
        try {
            backgroundThread?.join()
        } catch (_: InterruptedException) {}
        backgroundThread = null
        backgroundHandler = null
    }

    private fun reopenCamera() {
        closeCamera()
        if (textureView.isAvailable) {
            openCamera(textureView.width, textureView.height)
        }
    }

    @SuppressLint("MissingPermission")
    private fun openCamera(width: Int, height: Int) {
        val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        try {
            val targetFacing = if (isFrontCamera) {
                CameraCharacteristics.LENS_FACING_FRONT
            } else {
                CameraCharacteristics.LENS_FACING_BACK
            }

            var chosenId: String? = null
            for (id in manager.cameraIdList) {
                val chars = manager.getCameraCharacteristics(id)
                if (chars.get(CameraCharacteristics.LENS_FACING) == targetFacing) {
                    chosenId = id
                    break
                }
            }
            if (chosenId == null && manager.cameraIdList.isNotEmpty()) {
                chosenId = manager.cameraIdList[0]
            }
            cameraId = chosenId ?: return

            val chars = manager.getCameraCharacteristics(cameraId)
            sensorOrientation = chars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
            val map = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) ?: return

            val previewChoices = map.getOutputSizes(SurfaceTexture::class.java)
            previewSize = chooseOptimalSize(previewChoices, 1280, 720)

            val recorderChoices = map.getOutputSizes(MediaRecorder::class.java)
            videoSize = chooseOptimalSize(recorderChoices, 1280, 720)

            val jpegChoices = map.getOutputSizes(ImageFormat.JPEG)
            val jpegSize = chooseOptimalSize(jpegChoices, 1920, 1080)
            imageReader = ImageReader.newInstance(jpegSize.width, jpegSize.height, ImageFormat.JPEG, 2)

            if (!cameraLock.tryAcquire(2500, TimeUnit.MILLISECONDS)) {
                return
            }

            manager.openCamera(cameraId, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    cameraLock.release()
                    cameraDevice = camera
                    startPreview()
                }

                override fun onDisconnected(camera: CameraDevice) {
                    cameraLock.release()
                    camera.close()
                    cameraDevice = null
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    cameraLock.release()
                    camera.close()
                    cameraDevice = null
                }
            }, backgroundHandler)
        } catch (e: Exception) {
            cameraLock.release()
        }
    }

    private fun chooseOptimalSize(choices: Array<Size>?, maxW: Int, maxH: Int): Size {
        if (choices.isNullOrEmpty()) return Size(1280, 720)
        return choices
            .filter { it.width <= maxW && it.height <= maxH }
            .maxByOrNull { it.width * it.height }
            ?: choices.minByOrNull { it.width * it.height }
            ?: Size(1280, 720)
    }

    private fun startPreview() {
        val device = cameraDevice ?: return
        val texture = textureView.surfaceTexture ?: return
        try {
            closeSession()
            texture.setDefaultBufferSize(previewSize.width, previewSize.height)
            val previewSurface = Surface(texture)
            val readerSurface = imageReader?.surface

            val surfaces = mutableListOf(previewSurface)
            if (readerSurface != null) surfaces.add(readerSurface)

            val builder = device.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
            builder.addTarget(previewSurface)

            device.createCaptureSession(surfaces, object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(session: CameraCaptureSession) {
                    if (cameraDevice == null) return
                    captureSession = session
                    try {
                        builder.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO)
                        session.setRepeatingRequest(builder.build(), null, backgroundHandler)
                    } catch (_: Exception) {}
                }

                override fun onConfigureFailed(session: CameraCaptureSession) {}
            }, backgroundHandler)
        } catch (_: Exception) {}
    }

    private fun getPrivateDir(): File {
        val dir = File(cacheDir, "private_camera")
        if (!dir.exists()) dir.mkdirs()
        val noMedia = File(dir, ".nomedia")
        if (!noMedia.exists()) noMedia.createNewFile()
        return dir
    }

    private fun getJpegOrientation(): Int {
        val rotation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.rotation ?: Surface.ROTATION_0
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay.rotation
        }
        val degrees = when (rotation) {
            Surface.ROTATION_0 -> 0
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        return if (isFrontCamera) {
            (sensorOrientation + degrees) % 360
        } else {
            (sensorOrientation - degrees + 360) % 360
        }
    }

    private fun takePhoto() {
        val device = cameraDevice ?: return
        val session = captureSession ?: return
        val reader = imageReader ?: return

        try {
            val outFile = File(getPrivateDir(), "priv_photo_${System.currentTimeMillis()}.jpg")
            reader.setOnImageAvailableListener({ r ->
                val image = r.acquireLatestImage() ?: return@setOnImageAvailableListener
                try {
                    val buffer = image.planes[0].buffer
                    val bytes = ByteArray(buffer.remaining())
                    buffer.get(bytes)
                    FileOutputStream(outFile).use { it.write(bytes) }

                    runOnUiThread {
                        capturedPhotoPath = outFile.absolutePath
                        reviewImage.setImageBitmap(BitmapFactory.decodeFile(outFile.absolutePath))
                        reviewContainer.visibility = View.VISIBLE
                    }
                } finally {
                    image.close()
                }
            }, backgroundHandler)

            val captureBuilder = device.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE)
            captureBuilder.addTarget(reader.surface)
            captureBuilder.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO)
            captureBuilder.set(CaptureRequest.JPEG_ORIENTATION, getJpegOrientation())

            session.capture(captureBuilder.build(), null, backgroundHandler)
        } catch (e: Exception) {
            Toast.makeText(this, "Photo capture failed: ${e.message}", Toast.LENGTH_SHORT).show()
        }
    }

    private fun setupMediaRecorder(outFile: File): MediaRecorder {
        val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(this)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }
        val hasAudio = ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

        if (hasAudio) {
            mr.setAudioSource(MediaRecorder.AudioSource.MIC)
        }
        mr.setVideoSource(MediaRecorder.VideoSource.SURFACE)
        mr.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        mr.setOutputFile(outFile.absolutePath)
        mr.setVideoEncodingBitRate(4_000_000)
        mr.setVideoFrameRate(30)
        mr.setVideoSize(videoSize.width, videoSize.height)
        mr.setVideoEncoder(MediaRecorder.VideoEncoder.H264)
        if (hasAudio) {
            mr.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            mr.setAudioEncodingBitRate(128_000)
            mr.setAudioSamplingRate(44_100)
        }
        mr.setOrientationHint(getJpegOrientation())
        mr.prepare()
        return mr
    }

    private fun startVideoRecording() {
        val device = cameraDevice ?: return
        val texture = textureView.surfaceTexture ?: return
        try {
            closeSession()
            val outFile = File(getPrivateDir(), "priv_video_${System.currentTimeMillis()}.mp4")
            currentVideoPath = outFile.absolutePath

            val mr = setupMediaRecorder(outFile)
            mediaRecorder = mr

            texture.setDefaultBufferSize(previewSize.width, previewSize.height)
            val previewSurface = Surface(texture)
            val recorderSurface = mr.surface

            val builder = device.createCaptureRequest(CameraDevice.TEMPLATE_RECORD)
            builder.addTarget(previewSurface)
            builder.addTarget(recorderSurface)

            device.createCaptureSession(
                listOf(previewSurface, recorderSurface),
                object : CameraCaptureSession.StateCallback() {
                    override fun onConfigured(session: CameraCaptureSession) {
                        captureSession = session
                        try {
                            builder.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO)
                            session.setRepeatingRequest(builder.build(), null, backgroundHandler)
                            runOnUiThread {
                                try {
                                    mr.start()
                                    isRecording = true
                                    recordSeconds = 0
                                    updateUiState()
                                    uiHandler.postDelayed(timerRunnable, 1000)
                                } catch (e: Exception) {
                                    Toast.makeText(
                                        this@PrivateCameraActivity,
                                        "Could not start recording: ${e.message}",
                                        Toast.LENGTH_SHORT
                                    ).show()
                                }
                            }
                        } catch (_: Exception) {}
                    }

                    override fun onConfigureFailed(session: CameraCaptureSession) {}
                },
                backgroundHandler
            )
        } catch (e: Exception) {
            Toast.makeText(this, "Video setup failed: ${e.message}", Toast.LENGTH_SHORT).show()
        }
    }

    private fun stopVideoRecording(cancel: Boolean = false) {
        uiHandler.removeCallbacks(timerRunnable)
        isRecording = false

        try {
            captureSession?.stopRepeating()
            captureSession?.abortCaptures()
        } catch (_: Exception) {}

        try {
            mediaRecorder?.stop()
        } catch (_: Exception) {
            // If stopped before any frame was written, delete invalid file
            currentVideoPath?.let { File(it).delete() }
            currentVideoPath = null
        }

        try {
            mediaRecorder?.reset()
            mediaRecorder?.release()
        } catch (_: Exception) {}
        mediaRecorder = null

        val recordedPath = currentVideoPath
        if (cancel || recordedPath == null || !File(recordedPath).exists() || File(recordedPath).length() == 0L) {
            recordedPath?.let { File(it).delete() }
            currentVideoPath = null
            if (!cancel) {
                updateUiState()
                startPreview()
                Toast.makeText(this, "Recording too short", Toast.LENGTH_SHORT).show()
            }
            return
        }

        finishWithMedia(recordedPath, "VIDEO")
    }

    private fun finishWithMedia(path: String, mediaType: String) {
        val resultIntent = Intent().apply {
            putExtra(RESULT_PATH, path)
            putExtra(RESULT_MEDIA_TYPE, mediaType)
            putExtra(RESULT_VIEW_ONCE, isViewOnce)
        }
        setResult(RESULT_OK, resultIntent)
        finish()
    }

    private fun finishCanceled() {
        capturedPhotoPath?.let { File(it).delete() }
        currentVideoPath?.let { File(it).delete() }
        setResult(RESULT_CANCELED)
        finish()
    }

    private fun closeSession() {
        try {
            captureSession?.close()
        } catch (_: Exception) {}
        captureSession = null
    }

    private fun closeCamera() {
        try {
            cameraLock.acquire()
            closeSession()
            cameraDevice?.close()
            cameraDevice = null
            imageReader?.close()
            imageReader = null
        } catch (_: Exception) {
        } finally {
            cameraLock.release()
        }
    }
}

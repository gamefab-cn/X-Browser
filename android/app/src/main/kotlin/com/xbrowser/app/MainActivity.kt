package com.xbrowser.app

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.KeyEvent
import android.view.Surface
import android.view.WindowManager
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.xbrowser.app/camera_service"
        private const val EVENT_CHANNEL = "com.xbrowser.app/camera_events"
    }

    private var surfaceEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var previewSurface: Surface? = null
    private var previewProvider: ProcessCameraProvider? = null
    private var previewCamera: Camera? = null
    private var previewImageCapture: ImageCapture? = null
    private var currentPreviewLens: String = "back"

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        VolumeKeyController.setBeforeStartRecordingHook { stopPreviewInternal() }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    CameraServiceBridge.setEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    CameraServiceBridge.setEventSink(null)
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startPreview" -> {
                val lens = call.argument<String>("lensFacing") ?: "back"
                startPreview(lens, result)
            }
            "stopPreview" -> {
                stopPreviewInternal()
                result.success(null)
            }
            "takePhoto" -> {
                val lens = call.argument<String>("lensFacing") ?: "back"
                takePhoto(lens, result)
            }
            "startVideoRecording" -> {
                val lens = call.argument<String>("lensFacing") ?: "back"
                val quality = call.argument<String>("quality") ?: "hd"
                val enableAudio = call.argument<Boolean>("enableAudio") ?: true
                val nightMode = call.argument<Boolean>("nightMode")
                    ?: VolumeKeyController.isNightMode(applicationContext)
                startVideoRecording(lens, quality, enableAudio, nightMode, result)
            }
            "stopVideoRecording" -> {
                stopVideoRecording(result)
            }
            "getRecordingStatus" -> {
                result.success(CameraServiceBridge.toMap())
            }
            "listMedia" -> {
                ioExecutor.execute {
                    val items = VaultStorageManager.listVaultMedia(applicationContext)
                    mainHandler.post { result.success(items) }
                }
            }
            "deleteMedia" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.success(false)
                } else {
                    ioExecutor.execute {
                        val deleted = VaultStorageManager.deleteMedia(applicationContext, path)
                        mainHandler.post { result.success(deleted) }
                    }
                }
            }
            "wipeAllMedia" -> {
                ioExecutor.execute {
                    VaultStorageManager.wipeAllMedia(applicationContext)
                    mainHandler.post { result.success(true) }
                }
            }
            "exportToGallery" -> {
                val path = call.argument<String>("path")
                val isVideo = call.argument<Boolean>("isVideo") ?: false
                if (path.isNullOrEmpty()) {
                    result.success(false)
                } else {
                    ioExecutor.execute {
                        val ok = VaultStorageManager.exportToGallery(applicationContext, path, isVideo)
                        mainHandler.post { result.success(ok) }
                    }
                }
            }
            "getVaultPath" -> {
                result.success(VaultStorageManager.getVaultDir(applicationContext).absolutePath)
            }
            "setSecureFlag" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                runOnUiThread {
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(true)
                }
            }
            "isBatteryOptimizationIgnored" -> {
                val pm = getSystemService(PowerManager::class.java)
                val ignored = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && pm != null) {
                    pm.isIgnoringBatteryOptimizations(packageName)
                } else {
                    true
                }
                result.success(ignored)
            }
            "requestIgnoreBatteryOptimization" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    @SuppressLint("BatteryLife")
                    val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    runCatching { startActivity(intent) }
                }
                result.success(true)
            }
            "syncVolumeKeyConfig" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                val lens = call.argument<String>("lensFacing") ?: "back"
                val quality = call.argument<String>("quality") ?: "hd"
                val enableAudio = call.argument<Boolean>("enableAudio") ?: true
                val nightMode = call.argument<Boolean>("nightMode")
                    ?: VolumeKeyController.isNightMode(applicationContext)
                VolumeKeyController.saveConfig(
                    applicationContext,
                    enabled,
                    lens,
                    quality,
                    enableAudio,
                    nightMode,
                )
                result.success(true)
            }
            "getSupportedVideoResolutions" -> {
                val lens = call.argument<String>("lensFacing") ?: "back"
                CameraTuningHelper.querySupportedResolutions(applicationContext, lens) { items ->
                    mainHandler.post { result.success(items) }
                }
            }
            "setNightMode" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                VolumeKeyController.setNightMode(applicationContext, enabled)
                runOnUiThread {
                    CameraTuningHelper.applyNightVideoMode(previewCamera, enabled)
                }
                if (CameraServiceBridge.isRecording) {
                    CameraServiceBridge.getService()?.applyNightModeLive(enabled)
                } else {
                    CameraServiceBridge.updateNightMode(enabled)
                }
                result.success(true)
            }
            "isAccessibilityServiceEnabled" -> {
                result.success(VolumeKeyController.isAccessibilityServiceEnabled(applicationContext))
            }
            "openAccessibilitySettings" -> {
                val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                runCatching { startActivity(intent) }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun startPreview(lens: String, result: MethodChannel.Result) {
        if (CameraServiceBridge.isRecording) {
            result.error("RECORDING_ACTIVE", "Cannot start preview while background recording is active", null)
            return
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            result.error("NO_PERMISSION", "Camera permission not granted", null)
            return
        }

        stopPreviewInternal()
        currentPreviewLens = lens

        val renderer = flutterEngine?.renderer
        if (renderer == null) {
            result.error("NO_RENDERER", "Flutter renderer is unavailable", null)
            return
        }

        val entry = renderer.createSurfaceTexture()
        surfaceEntry = entry

        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                previewProvider = provider
                provider.unbindAll()

                val selector = if (lens == "front") {
                    CameraSelector.DEFAULT_FRONT_CAMERA
                } else {
                    CameraSelector.DEFAULT_BACK_CAMERA
                }

                val preview = Preview.Builder().build()
                val imgCapture = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                    .build()
                previewImageCapture = imgCapture

                val camera = provider.bindToLifecycle(this, selector, preview, imgCapture)
                previewCamera = camera
                CameraTuningHelper.applyNightVideoMode(
                    camera,
                    VolumeKeyController.isNightMode(applicationContext),
                )
                val sensorRotation = camera.cameraInfo.sensorRotationDegrees

                var replied = false
                preview.setSurfaceProvider(ContextCompat.getMainExecutor(this)) { request ->
                    val resolution = request.resolution
                    val surfaceTexture = entry.surfaceTexture()
                    surfaceTexture.setDefaultBufferSize(resolution.width, resolution.height)
                    val surface = Surface(surfaceTexture)
                    previewSurface?.release()
                    previewSurface = surface

                    request.provideSurface(surface, ContextCompat.getMainExecutor(this)) {
                        runCatching { surface.release() }
                    }

                    if (!replied) {
                        replied = true
                        result.success(
                            mapOf(
                                "textureId" to entry.id(),
                                "width" to resolution.width,
                                "height" to resolution.height,
                                "sensorRotation" to sensorRotation,
                            ),
                        )
                    }
                }
            } catch (t: Throwable) {
                stopPreviewInternal()
                result.error("PREVIEW_ERROR", t.message ?: "Failed to start camera preview", null)
            }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun stopPreviewInternal() {
        runCatching { previewProvider?.unbindAll() }
        previewProvider = null
        previewCamera = null
        previewImageCapture = null
        runCatching { previewSurface?.release() }
        previewSurface = null
        runCatching { surfaceEntry?.release() }
        surfaceEntry = null
    }

    private fun takePhoto(lens: String, result: MethodChannel.Result) {
        if (CameraServiceBridge.isRecording) {
            val service = CameraServiceBridge.getService()
            if (service == null) {
                result.error("SERVICE_UNAVAILABLE", "Background camera service unavailable", null)
                return
            }
            service.capturePhotoDuringRecording { outcome ->
                outcome
                    .onSuccess { map -> result.success(map) }
                    .onFailure { err -> result.error("PHOTO_ERROR", err.message, null) }
            }
            return
        }

        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            result.error("NO_PERMISSION", "Camera permission not granted", null)
            return
        }

        val boundCapture = previewImageCapture
        if (boundCapture != null && currentPreviewLens == lens) {
            savePictureWithCapture(boundCapture, unbindAfter = false, result = result)
            return
        }

        // Transiently bind ImageCapture if preview isn't open
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                previewProvider = provider
                provider.unbindAll()
                val selector = if (lens == "front") {
                    CameraSelector.DEFAULT_FRONT_CAMERA
                } else {
                    CameraSelector.DEFAULT_BACK_CAMERA
                }
                val imgCapture = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                    .build()
                provider.bindToLifecycle(this, selector, imgCapture)
                savePictureWithCapture(imgCapture, unbindAfter = true, result = result)
            } catch (t: Throwable) {
                result.error("PHOTO_ERROR", t.message ?: "Failed to bind camera for photo", null)
            }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun savePictureWithCapture(
        imgCapture: ImageCapture,
        unbindAfter: Boolean,
        result: MethodChannel.Result,
    ) {
        val photoFile = VaultStorageManager.createPhotoFile(applicationContext)
        val outputOptions = ImageCapture.OutputFileOptions.Builder(photoFile).build()
        imgCapture.takePicture(
            outputOptions,
            ioExecutor,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(outputFileResults: ImageCapture.OutputFileResults) {
                    VaultStorageManager.stripExifMetadata(photoFile)
                    val map = mapOf(
                        "path" to photoFile.absolutePath,
                        "name" to photoFile.name,
                        "sizeBytes" to photoFile.length(),
                        "modifiedAtMs" to photoFile.lastModified(),
                    )
                    mainHandler.post {
                        if (unbindAfter) {
                            runCatching { previewProvider?.unbindAll() }
                        }
                        result.success(map)
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    runCatching { photoFile.delete() }
                    mainHandler.post {
                        if (unbindAfter) {
                            runCatching { previewProvider?.unbindAll() }
                        }
                        result.error("PHOTO_ERROR", exception.message ?: "Failed to capture photo", null)
                    }
                }
            },
        )
    }

    private fun startVideoRecording(
        lens: String,
        quality: String,
        enableAudio: Boolean,
        nightMode: Boolean,
        result: MethodChannel.Result,
    ) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            result.error("NO_PERMISSION", "Camera permission not granted", null)
            return
        }
        // Release Activity-bound preview so BackgroundCameraService owns the camera cleanly
        stopPreviewInternal()

        val intent = Intent(this, BackgroundCameraService::class.java).apply {
            action = BackgroundCameraService.ACTION_START
            putExtra(BackgroundCameraService.EXTRA_LENS_FACING, lens)
            putExtra(BackgroundCameraService.EXTRA_QUALITY, quality)
            putExtra(BackgroundCameraService.EXTRA_ENABLE_AUDIO, enableAudio)
            putExtra(BackgroundCameraService.EXTRA_NIGHT_MODE, nightMode)
        }
        ContextCompat.startForegroundService(this, intent)
        result.success(true)
    }

    private fun stopVideoRecording(result: MethodChannel.Result) {
        val service = CameraServiceBridge.getService()
        if (service != null) {
            service.stopRecordingInternal()
            result.success(true)
            return
        }
        val intent = Intent(this, BackgroundCameraService::class.java).apply {
            action = BackgroundCameraService.ACTION_STOP
        }
        runCatching { startService(intent) }
        result.success(true)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (event != null && event.repeatCount == 0 && VolumeKeyController.isEnabled(applicationContext)) {
            when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    if (VolumeKeyController.handleVolumeUp(applicationContext)) {
                        return true
                    }
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    if (VolumeKeyController.handleVolumeDown(applicationContext)) {
                        return true
                    }
                }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onPause() {
        if (!CameraServiceBridge.isRecording) {
            stopPreviewInternal()
        }
        super.onPause()
    }

    override fun onDestroy() {
        VolumeKeyController.setBeforeStartRecordingHook(null)
        stopPreviewInternal()
        ioExecutor.shutdown()
        super.onDestroy()
    }
}

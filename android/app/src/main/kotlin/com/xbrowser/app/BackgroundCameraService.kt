package com.xbrowser.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FallbackStrategy
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class BackgroundCameraService : LifecycleService() {

    companion object {
        const val ACTION_START = "com.xbrowser.app.action.START_RECORDING"
        const val ACTION_STOP = "com.xbrowser.app.action.STOP_RECORDING"
        const val EXTRA_LENS_FACING = "lensFacing"
        const val EXTRA_QUALITY = "quality"
        const val EXTRA_ENABLE_AUDIO = "enableAudio"

        private const val CHANNEL_ID = "xbrowser_bg_service"
        private const val NOTIFICATION_ID = 1001
        private const val WAKE_LOCK_TIMEOUT_MS = 4 * 60 * 60 * 1000L // 4 hours safety cap
        private const val STOP_FINALIZE_TIMEOUT_MS = 5000L
    }

    private var cameraProvider: ProcessCameraProvider? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var imageCapture: ImageCapture? = null
    private var activeRecording: Recording? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var currentOutputFile: File? = null
    private var lastEventEmitMs: Long = 0L
    private var isStopping = false

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private val forceCleanupRunnable = Runnable {
        if (isStopping) {
            finishAndStopService(
                savedPath = currentOutputFile?.takeIf { it.exists() && it.length() > 0L }?.absolutePath,
                error = null,
            )
        }
    }

    override fun onCreate() {
        super.onCreate()
        CameraServiceBridge.attachService(this)
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        when (intent?.action) {
            ACTION_STOP -> {
                stopRecordingInternal()
                return START_NOT_STICKY
            }
            ACTION_START, null -> {
                val lens = intent?.getStringExtra(EXTRA_LENS_FACING) ?: "back"
                val quality = intent?.getStringExtra(EXTRA_QUALITY) ?: "hd"
                val audio = intent?.getBooleanExtra(EXTRA_ENABLE_AUDIO, true) ?: true

                if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
                    CameraServiceBridge.updateStopped(null, "Missing CAMERA permission")
                    stopSelf()
                    return START_NOT_STICKY
                }

                val hasAudioPerm = ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.RECORD_AUDIO,
                ) == PackageManager.PERMISSION_GRANTED
                val effectiveAudio = audio && hasAudioPerm

                startForegroundCompat(effectiveAudio)

                if (activeRecording != null) {
                    // Already recording; keep current session active
                    return START_STICKY
                }

                acquireWakeLock()
                startCameraAndRecord(lens, quality, effectiveAudio)
                return START_STICKY
            }
            else -> return START_NOT_STICKY
        }
    }

    private fun startForegroundCompat(includeMicrophone: Boolean) {
        val notification = buildNotification()
        val fgsType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            var type = ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
            if (includeMicrophone) {
                type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            }
            type
        } else {
            0
        }
        ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, fgsType)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "X Browser 后台服务",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "保持后台页面与媒体服务稳定运行"
                    setShowBadge(false)
                    enableVibration(false)
                    setSound(null, null)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopIntent = Intent(this, BackgroundCameraService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("X Browser")
            .setContentText("后台媒体服务运行中")
            .setSmallIcon(android.R.drawable.presence_video_online)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(contentPendingIntent)
            .addAction(android.R.drawable.ic_media_pause, "停止", stopPendingIntent)
            .build()
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(PowerManager::class.java) ?: return
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "xbrowser:bg_camera").apply {
            setReferenceCounted(false)
            acquire(WAKE_LOCK_TIMEOUT_MS)
        }
    }

    private fun releaseWakeLock() {
        runCatching {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        }
        wakeLock = null
    }

    @SuppressLint("MissingPermission")
    private fun startCameraAndRecord(lens: String, qualityKey: String, enableAudio: Boolean) {
        isStopping = false
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                cameraProvider = provider
                provider.unbindAll()

                val selector = if (lens == "front") {
                    CameraSelector.DEFAULT_FRONT_CAMERA
                } else {
                    CameraSelector.DEFAULT_BACK_CAMERA
                }

                val preferredQuality = when (qualityKey.lowercase()) {
                    "sd" -> Quality.SD
                    "fhd" -> Quality.FHD
                    else -> Quality.HD
                }
                val qualitySelector = QualitySelector.fromOrderedList(
                    listOf(preferredQuality, Quality.HD, Quality.SD),
                    FallbackStrategy.lowerQualityOrHigherThan(Quality.SD),
                )

                val recorder = Recorder.Builder()
                    .setQualitySelector(qualitySelector)
                    .build()
                val vidCapture = VideoCapture.withOutput(recorder)
                val imgCapture = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                    .build()

                try {
                    provider.bindToLifecycle(this, selector, vidCapture, imgCapture)
                    imageCapture = imgCapture
                } catch (_: IllegalArgumentException) {
                    // Fallback for devices that cannot combine VideoCapture + ImageCapture simultaneously
                    provider.unbindAll()
                    provider.bindToLifecycle(this, selector, vidCapture)
                    imageCapture = null
                }
                videoCapture = vidCapture

                val outputFile = VaultStorageManager.createVideoFile(this)
                currentOutputFile = outputFile
                val outputOptions = FileOutputOptions.Builder(outputFile).build()

                var pending = vidCapture.output.prepareRecording(this, outputOptions)
                if (enableAudio) {
                    pending = pending.withAudioEnabled()
                }

                CameraServiceBridge.updateStarted(
                    filePath = outputFile.absolutePath,
                    lensFacing = lens,
                    quality = qualityKey,
                    enableAudio = enableAudio,
                )

                activeRecording = pending.start(ContextCompat.getMainExecutor(this)) { event ->
                    when (event) {
                        is VideoRecordEvent.Start -> {
                            lastEventEmitMs = System.currentTimeMillis()
                        }
                        is VideoRecordEvent.Status -> {
                            val now = System.currentTimeMillis()
                            if (now - lastEventEmitMs >= 500L) {
                                lastEventEmitMs = now
                                val stats = event.recordingStats
                                val durationSec = stats.recordedDurationNanos / 1_000_000_000L
                                CameraServiceBridge.updateProgress(
                                    durationSec = durationSec,
                                    fileSizeBytes = stats.numBytesRecorded,
                                )
                            }
                        }
                        is VideoRecordEvent.Finalize -> {
                            mainHandler.removeCallbacks(forceCleanupRunnable)
                            val savedFile = currentOutputFile
                            val hasError = event.hasError()
                            val savedPath = if (savedFile != null && savedFile.exists() && savedFile.length() > 0L) {
                                savedFile.absolutePath
                            } else {
                                null
                            }
                            if (savedFile != null && savedPath != null) {
                                ioExecutor.execute {
                                    VaultStorageManager.generateVideoThumbnail(applicationContext, savedFile)
                                }
                            }
                            val errMsg = if (hasError && savedPath == null) {
                                "Video finalize error (${event.error})"
                            } else {
                                null
                            }
                            finishAndStopService(savedPath, errMsg)
                        }
                    }
                }
            } catch (t: Throwable) {
                finishAndStopService(null, t.message ?: "Failed to start background camera")
            }
        }, ContextCompat.getMainExecutor(this))
    }

    fun stopRecordingInternal() {
        val rec = activeRecording
        if (rec == null) {
            finishAndStopService(null, null)
            return
        }
        if (isStopping) return
        isStopping = true
        mainHandler.postDelayed(forceCleanupRunnable, STOP_FINALIZE_TIMEOUT_MS)
        runCatching { rec.stop() }
    }

    fun capturePhotoDuringRecording(onComplete: (Result<Map<String, Any?>>) -> Unit) {
        val capture = imageCapture
        if (capture == null) {
            onComplete(Result.failure(IllegalStateException("当前设备录像时不支持同步抓拍")))
            return
        }
        val photoFile = VaultStorageManager.createPhotoFile(this)
        val outputOptions = ImageCapture.OutputFileOptions.Builder(photoFile).build()
        capture.takePicture(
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
                    mainHandler.post { onComplete(Result.success(map)) }
                }

                override fun onError(exception: ImageCaptureException) {
                    runCatching { photoFile.delete() }
                    mainHandler.post { onComplete(Result.failure(exception)) }
                }
            },
        )
    }

    private fun finishAndStopService(savedPath: String?, error: String?) {
        mainHandler.removeCallbacks(forceCleanupRunnable)
        activeRecording = null
        isStopping = false
        runCatching { cameraProvider?.unbindAll() }
        videoCapture = null
        imageCapture = null
        releaseWakeLock()
        CameraServiceBridge.updateStopped(savedPath, error)
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(forceCleanupRunnable)
        runCatching { activeRecording?.stop() }
        activeRecording = null
        runCatching { cameraProvider?.unbindAll() }
        releaseWakeLock()
        CameraServiceBridge.detachService(this)
        ioExecutor.shutdown()
        super.onDestroy()
    }
}

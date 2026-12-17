package com.xbrowser.app

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import java.lang.ref.WeakReference

object CameraServiceBridge {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    var isRecording: Boolean = false
        private set

    @Volatile
    var startedAtMs: Long = 0L
        private set

    @Volatile
    var durationSec: Long = 0L
        private set

    @Volatile
    var fileSizeBytes: Long = 0L
        private set

    @Volatile
    var currentFilePath: String? = null
        private set

    @Volatile
    var lensFacing: String = "back"
        private set

    @Volatile
    var quality: String = "hd"
        private set

    @Volatile
    var enableAudio: Boolean = true
        private set

    @Volatile
    var nightMode: Boolean = false
        private set

    @Volatile
    private var serviceRef: WeakReference<BackgroundCameraService>? = null

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    fun attachService(service: BackgroundCameraService) {
        serviceRef = WeakReference(service)
    }

    fun detachService(service: BackgroundCameraService) {
        if (serviceRef?.get() === service) {
            serviceRef = null
        }
    }

    fun getService(): BackgroundCameraService? = serviceRef?.get()

    fun setEventSink(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun updateStarted(
        filePath: String,
        lensFacing: String,
        quality: String,
        enableAudio: Boolean,
        nightMode: Boolean,
    ) {
        this.isRecording = true
        this.startedAtMs = System.currentTimeMillis()
        this.durationSec = 0L
        this.fileSizeBytes = 0L
        this.currentFilePath = filePath
        this.lensFacing = lensFacing
        this.quality = quality
        this.enableAudio = enableAudio
        this.nightMode = nightMode
        emitEvent("recording_started")
    }

    fun updateNightMode(enabled: Boolean) {
        this.nightMode = enabled
        emitEvent("night_mode_changed")
    }

    fun updateProgress(durationSec: Long, fileSizeBytes: Long) {
        this.durationSec = durationSec
        this.fileSizeBytes = fileSizeBytes
        emitEvent("recording_progress")
    }

    fun updateStopped(savedPath: String?, errorMessage: String? = null) {
        val finalDuration = this.durationSec
        val finalBytes = this.fileSizeBytes
        this.isRecording = false
        this.startedAtMs = 0L
        this.durationSec = 0L
        this.fileSizeBytes = 0L
        this.currentFilePath = null

        val payload = hashMapOf<String, Any?>(
            "type" to if (errorMessage == null) "recording_stopped" else "recording_error",
            "isRecording" to false,
            "durationSec" to finalDuration,
            "fileSizeBytes" to finalBytes,
            "savedPath" to savedPath,
            "error" to errorMessage,
        )
        postEvent(payload)
    }

    fun toMap(): Map<String, Any?> {
        return mapOf(
            "isRecording" to isRecording,
            "startedAtMs" to startedAtMs,
            "durationSec" to durationSec,
            "fileSizeBytes" to fileSizeBytes,
            "currentFilePath" to currentFilePath,
            "lensFacing" to lensFacing,
            "quality" to quality,
            "enableAudio" to enableAudio,
            "nightMode" to nightMode,
        )
    }

    private fun emitEvent(type: String) {
        val payload = HashMap<String, Any?>(toMap())
        payload["type"] = type
        postEvent(payload)
    }

    private fun postEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }
}

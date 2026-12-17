package com.xbrowser.app

import android.Manifest
import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.VolumeProvider
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.text.TextUtils
import androidx.core.content.ContextCompat

object VolumeKeyController {
    private const val PREFS_NAME = "xbrowser_native_prefs"
    private const val KEY_ENABLED = "volume_key_enabled"
    private const val KEY_LENS = "lens_facing"
    private const val KEY_QUALITY = "quality"
    private const val KEY_AUDIO = "enable_audio"
    private const val KEY_NIGHT_MODE = "night_mode"
    private const val DEBOUNCE_MS = 600L

    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var lastTriggerAtMs: Long = 0L

    @Volatile
    private var beforeStartRecordingHook: (() -> Unit)? = null

    fun setBeforeStartRecordingHook(hook: (() -> Unit)?) {
        beforeStartRecordingHook = hook
    }

    fun saveConfig(
        context: Context,
        enabled: Boolean,
        lensFacing: String,
        quality: String,
        enableAudio: Boolean,
        nightMode: Boolean,
    ) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_ENABLED, enabled)
            .putString(KEY_LENS, lensFacing)
            .putString(KEY_QUALITY, quality)
            .putBoolean(KEY_AUDIO, enableAudio)
            .putBoolean(KEY_NIGHT_MODE, nightMode)
            .apply()
    }

    fun setNightMode(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_NIGHT_MODE, enabled)
            .apply()
    }

    fun isNightMode(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_NIGHT_MODE, false)
    }

    fun isEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_ENABLED, true)
    }

    fun handleVolumeUp(context: Context): Boolean {
        val appContext = context.applicationContext
        if (!isEnabled(appContext)) return false

        val now = System.currentTimeMillis()
        if (now - lastTriggerAtMs < DEBOUNCE_MS) return true
        lastTriggerAtMs = now

        if (CameraServiceBridge.isRecording) {
            return true
        }

        if (ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.CAMERA,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }

        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val lens = prefs.getString(KEY_LENS, "back") ?: "back"
        val quality = prefs.getString(KEY_QUALITY, "hd") ?: "hd"
        val audio = prefs.getBoolean(KEY_AUDIO, true)
        val nightMode = prefs.getBoolean(KEY_NIGHT_MODE, false)

        val startTask = Runnable {
            runCatching { beforeStartRecordingHook?.invoke() }
            val intent = Intent(appContext, BackgroundCameraService::class.java).apply {
                action = BackgroundCameraService.ACTION_START
                putExtra(BackgroundCameraService.EXTRA_LENS_FACING, lens)
                putExtra(BackgroundCameraService.EXTRA_QUALITY, quality)
                putExtra(BackgroundCameraService.EXTRA_ENABLE_AUDIO, audio)
                putExtra(BackgroundCameraService.EXTRA_NIGHT_MODE, nightMode)
            }
            runCatching { ContextCompat.startForegroundService(appContext, intent) }
            vibrateStart(appContext)
        }

        if (Looper.myLooper() == Looper.getMainLooper()) {
            startTask.run()
        } else {
            mainHandler.post(startTask)
        }
        return true
    }

    fun handleVolumeDown(context: Context): Boolean {
        val appContext = context.applicationContext
        if (!isEnabled(appContext)) return false
        if (!CameraServiceBridge.isRecording) return false

        val now = System.currentTimeMillis()
        if (now - lastTriggerAtMs < DEBOUNCE_MS) return true
        lastTriggerAtMs = now

        val stopTask = Runnable {
            val service = CameraServiceBridge.getService()
            if (service != null) {
                service.stopRecordingInternal()
            } else {
                val intent = Intent(appContext, BackgroundCameraService::class.java).apply {
                    action = BackgroundCameraService.ACTION_STOP
                }
                runCatching { appContext.startService(intent) }
            }
            vibrateStop(appContext)
        }

        if (Looper.myLooper() == Looper.getMainLooper()) {
            stopTask.run()
        } else {
            mainHandler.post(stopTask)
        }
        return true
    }

    fun isAccessibilityServiceEnabled(context: Context): Boolean {
        if (VolumeKeyAccessibilityService.isRunning) return true
        val expectedComponent = ComponentName(context, VolumeKeyAccessibilityService::class.java)
        val enabledServices = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val splitter = TextUtils.SimpleStringSplitter(':')
        splitter.setString(enabledServices)
        while (splitter.hasNext()) {
            val componentName = ComponentName.unflattenFromString(splitter.next())
            if (componentName == expectedComponent) {
                return true
            }
        }
        return false
    }

    fun createVolumeMediaSession(context: Context, tag: String): MediaSession {
        val appContext = context.applicationContext
        val session = MediaSession(appContext, tag)
        val state = PlaybackState.Builder()
            .setActions(PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE)
            .setState(PlaybackState.STATE_PLAYING, 0L, 1.0f)
            .build()
        session.setPlaybackState(state)
        session.setPlaybackToRemote(
            object : VolumeProvider(VOLUME_CONTROL_RELATIVE, 100, 50) {
                override fun onAdjustVolume(direction: Int) {
                    if (direction > 0) {
                        handleVolumeUp(appContext)
                    } else if (direction < 0) {
                        handleVolumeDown(appContext)
                    }
                }
            },
        )
        session.isActive = true
        return session
    }

    @SuppressLint("MissingPermission")
    private fun vibrateStart(context: Context) {
        runCatching {
            val vibrator = getVibrator(context) ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createOneShot(55L, VibrationEffect.DEFAULT_AMPLITUDE),
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(55L)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun vibrateStop(context: Context) {
        runCatching {
            val vibrator = getVibrator(context) ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createWaveform(longArrayOf(0L, 50L, 65L, 50L), -1),
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(longArrayOf(0L, 50L, 65L, 50L), -1)
            }
        }
    }

    private fun getVibrator(context: Context): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }
}

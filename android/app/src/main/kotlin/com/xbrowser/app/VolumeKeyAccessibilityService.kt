package com.xbrowser.app

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.session.MediaSession
import android.os.PowerManager
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import androidx.core.content.ContextCompat

class VolumeKeyAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile
        var isRunning: Boolean = false
            private set
    }

    private var screenOffMediaSession: MediaSession? = null
    private var receiverRegistered: Boolean = false
    private val swallowedUpKeyCodes = HashSet<Int>()

    private val screenStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> activateScreenOffSession()
                Intent.ACTION_SCREEN_ON -> releaseScreenOffSession()
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        isRunning = true
        registerScreenReceiver()
        val pm = getSystemService(PowerManager::class.java)
        if (pm != null && !pm.isInteractive) {
            activateScreenOffSession()
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Key filtering only; no accessibility event inspection needed.
    }

    override fun onInterrupt() {
        releaseScreenOffSession()
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        if (!VolumeKeyController.isEnabled(this)) {
            return super.onKeyEvent(event)
        }

        val keyCode = event.keyCode
        if (keyCode != KeyEvent.KEYCODE_VOLUME_UP && keyCode != KeyEvent.KEYCODE_VOLUME_DOWN) {
            return super.onKeyEvent(event)
        }

        if (event.action == KeyEvent.ACTION_DOWN) {
            if (event.repeatCount > 0) {
                return swallowedUpKeyCodes.contains(keyCode) || super.onKeyEvent(event)
            }
            val consumed = when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> VolumeKeyController.handleVolumeUp(this)
                KeyEvent.KEYCODE_VOLUME_DOWN -> VolumeKeyController.handleVolumeDown(this)
                else -> false
            }
            if (consumed) {
                swallowedUpKeyCodes.add(keyCode)
                return true
            }
        } else if (event.action == KeyEvent.ACTION_UP) {
            if (swallowedUpKeyCodes.remove(keyCode)) {
                return true
            }
        }
        return super.onKeyEvent(event)
    }

    private fun registerScreenReceiver() {
        if (receiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
        }
        ContextCompat.registerReceiver(
            this,
            screenStateReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        receiverRegistered = true
    }

    private fun unregisterScreenReceiver() {
        if (!receiverRegistered) return
        runCatching { unregisterReceiver(screenStateReceiver) }
        receiverRegistered = false
    }

    private fun activateScreenOffSession() {
        if (!VolumeKeyController.isEnabled(this)) return
        if (screenOffMediaSession != null) return
        runCatching {
            screenOffMediaSession =
                VolumeKeyController.createVolumeMediaSession(this, "XBrowserScreenOffVol")
        }
    }

    private fun releaseScreenOffSession() {
        runCatching {
            screenOffMediaSession?.isActive = false
            screenOffMediaSession?.release()
        }
        screenOffMediaSession = null
    }

    override fun onUnbind(intent: Intent?): Boolean {
        cleanup()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        cleanup()
        super.onDestroy()
    }

    private fun cleanup() {
        isRunning = false
        swallowedUpKeyCodes.clear()
        unregisterScreenReceiver()
        releaseScreenOffSession()
    }
}

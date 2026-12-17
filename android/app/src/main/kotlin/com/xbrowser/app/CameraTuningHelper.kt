package com.xbrowser.app

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.util.Range
import android.util.Size
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.DynamicRange
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.core.content.ContextCompat

object CameraTuningHelper {

    private data class QualityMeta(
        val quality: Quality,
        val key: String,
        val label: String,
        val fallbackWidth: Int,
        val fallbackHeight: Int,
    )

    private val orderedQualities = listOf(
        QualityMeta(Quality.SD, "sd", "480P", 720, 480),
        QualityMeta(Quality.HD, "hd", "720P", 1280, 720),
        QualityMeta(Quality.FHD, "fhd", "1080P", 1920, 1080),
        QualityMeta(Quality.UHD, "uhd", "4K", 3840, 2160),
    )

    fun querySupportedResolutions(
        context: Context,
        lensFacing: String,
        onResult: (List<Map<String, Any>>) -> Unit,
    ) {
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            val list = runCatching {
                val provider = future.get()
                val selector = if (lensFacing == "front") {
                    CameraSelector.DEFAULT_FRONT_CAMERA
                } else {
                    CameraSelector.DEFAULT_BACK_CAMERA
                }
                val cameraInfo = selector.filter(provider.availableCameraInfos).firstOrNull()
                    ?: return@runCatching defaultResolutionMaps()

                val capabilities = Recorder.getVideoCapabilities(cameraInfo)
                val supported = capabilities.getSupportedQualities(DynamicRange.SDR)

                val mapped = orderedQualities.mapNotNull { meta ->
                    if (!supported.contains(meta.quality)) return@mapNotNull null
                    @Suppress("DEPRECATION")
                    val resolved: Size? = QualitySelector.getResolution(cameraInfo, meta.quality)
                    val w = resolved?.width ?: meta.fallbackWidth
                    val h = resolved?.height ?: meta.fallbackHeight
                    mapOf(
                        "key" to meta.key,
                        "label" to meta.label,
                        "width" to w,
                        "height" to h,
                        "displayText" to "${meta.label} (${w}×${h})",
                    )
                }
                if (mapped.isEmpty()) defaultResolutionMaps() else mapped
            }.getOrElse { defaultResolutionMaps() }

            onResult(list)
        }, ContextCompat.getMainExecutor(context))
    }

    private fun defaultResolutionMaps(): List<Map<String, Any>> {
        return listOf(
            mapOf("key" to "sd", "label" to "480P", "width" to 720, "height" to 480, "displayText" to "480P (720×480)"),
            mapOf("key" to "hd", "label" to "720P", "width" to 1280, "height" to 720, "displayText" to "720P (1280×720)"),
            mapOf("key" to "fhd", "label" to "1080P", "width" to 1920, "height" to 1080, "displayText" to "1080P (1920×1080)"),
        )
    }

    @Suppress("OPT_IN_USAGE")
    fun applyNightVideoMode(camera: Camera?, enabled: Boolean) {
        if (camera == null) return
        runCatching {
            val exposureState = camera.cameraInfo.exposureState
            if (exposureState.isExposureCompensationSupported) {
                val range = exposureState.exposureCompensationRange
                val targetIndex = if (enabled) {
                    (range.upper * 0.55f).toInt().coerceIn(0, range.upper)
                } else {
                    0.coerceIn(range.lower, range.upper)
                }
                camera.cameraControl.setExposureCompensationIndex(targetIndex)
            }

            val camera2Control = Camera2CameraControl.from(camera.cameraControl)
            if (!enabled) {
                camera2Control.clearCaptureRequestOptions()
                return@runCatching
            }

            val camera2Info = Camera2CameraInfo.from(camera.cameraInfo)
            val optionsBuilder = CaptureRequestOptions.Builder()

            val fpsRanges: Array<Range<Int>>? = camera2Info.getCameraCharacteristic(
                CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES,
            )
            val lowLightFps = fpsRanges
                ?.filter { it.lower <= 15 && it.upper >= 24 }
                ?.minByOrNull { it.lower }
            if (lowLightFps != null) {
                optionsBuilder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE,
                    lowLightFps,
                )
            }

            val nrModes = camera2Info.getCameraCharacteristic(
                CameraCharacteristics.NOISE_REDUCTION_AVAILABLE_NOISE_REDUCTION_MODES,
            )
            if (nrModes != null && nrModes.contains(CameraMetadata.NOISE_REDUCTION_MODE_HIGH_QUALITY)) {
                optionsBuilder.setCaptureRequestOption(
                    CaptureRequest.NOISE_REDUCTION_MODE,
                    CameraMetadata.NOISE_REDUCTION_MODE_HIGH_QUALITY,
                )
            }

            val sceneModes = camera2Info.getCameraCharacteristic(
                CameraCharacteristics.CONTROL_AVAILABLE_SCENE_MODES,
            )
            if (sceneModes != null && sceneModes.contains(CameraMetadata.CONTROL_SCENE_MODE_NIGHT)) {
                optionsBuilder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_MODE,
                    CameraMetadata.CONTROL_MODE_USE_SCENE_MODE,
                )
                optionsBuilder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_SCENE_MODE,
                    CameraMetadata.CONTROL_SCENE_MODE_NIGHT,
                )
            }

            camera2Control.setCaptureRequestOptions(optionsBuilder.build())
        }
    }
}

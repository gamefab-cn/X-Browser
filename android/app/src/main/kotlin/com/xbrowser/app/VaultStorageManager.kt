package com.xbrowser.app

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.exifinterface.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object VaultStorageManager {
    private const val VAULT_DIR_NAME = "private_vault"
    private const val THUMBS_DIR_NAME = ".thumbs"
    private const val NOMEDIA_NAME = ".nomedia"

    private val timestampFormat = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US)

    fun getVaultDir(context: Context): File {
        val dir = File(context.filesDir, VAULT_DIR_NAME)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        val nomedia = File(dir, NOMEDIA_NAME)
        if (!nomedia.exists()) {
            runCatching { nomedia.createNewFile() }
        }
        return dir
    }

    fun getThumbsDir(context: Context): File {
        val dir = File(getVaultDir(context), THUMBS_DIR_NAME)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        val nomedia = File(dir, NOMEDIA_NAME)
        if (!nomedia.exists()) {
            runCatching { nomedia.createNewFile() }
        }
        return dir
    }

    @Synchronized
    fun createPhotoFile(context: Context): File {
        val stamp = timestampFormat.format(Date())
        return File(getVaultDir(context), "IMG_$stamp.jpg")
    }

    @Synchronized
    fun createVideoFile(context: Context): File {
        val stamp = timestampFormat.format(Date())
        return File(getVaultDir(context), "VID_$stamp.mp4")
    }

    fun stripExifMetadata(file: File) {
        if (!file.exists()) return
        runCatching {
            val exif = ExifInterface(file.absolutePath)
            val orientation = exif.getAttribute(ExifInterface.TAG_ORIENTATION)
            val tagsToClear = listOf(
                ExifInterface.TAG_GPS_LATITUDE,
                ExifInterface.TAG_GPS_LATITUDE_REF,
                ExifInterface.TAG_GPS_LONGITUDE,
                ExifInterface.TAG_GPS_LONGITUDE_REF,
                ExifInterface.TAG_GPS_ALTITUDE,
                ExifInterface.TAG_GPS_ALTITUDE_REF,
                ExifInterface.TAG_GPS_TIMESTAMP,
                ExifInterface.TAG_GPS_DATESTAMP,
                ExifInterface.TAG_GPS_PROCESSING_METHOD,
                ExifInterface.TAG_GPS_AREA_INFORMATION,
                ExifInterface.TAG_MAKE,
                ExifInterface.TAG_MODEL,
                ExifInterface.TAG_SOFTWARE,
                ExifInterface.TAG_DATETIME,
                ExifInterface.TAG_DATETIME_ORIGINAL,
                ExifInterface.TAG_DATETIME_DIGITIZED,
                ExifInterface.TAG_USER_COMMENT,
                ExifInterface.TAG_IMAGE_DESCRIPTION,
                ExifInterface.TAG_ARTIST,
                ExifInterface.TAG_COPYRIGHT,
                ExifInterface.TAG_BODY_SERIAL_NUMBER,
                ExifInterface.TAG_LENS_MAKE,
                ExifInterface.TAG_LENS_MODEL,
                ExifInterface.TAG_LENS_SERIAL_NUMBER,
            )
            for (tag in tagsToClear) {
                exif.setAttribute(tag, null)
            }
            if (orientation != null) {
                exif.setAttribute(ExifInterface.TAG_ORIENTATION, orientation)
            }
            exif.saveAttributes()
        }
    }

    fun getThumbFileForVideo(context: Context, videoFile: File): File {
        return File(getThumbsDir(context), "${videoFile.nameWithoutExtension}.jpg")
    }

    fun generateVideoThumbnail(context: Context, videoFile: File): File? {
        if (!videoFile.exists() || videoFile.length() == 0L) return null
        val thumbFile = getThumbFileForVideo(context, videoFile)
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(videoFile.absolutePath)
            val frame = retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return null
            val maxDim = 480
            val scaled = if (frame.width > maxDim || frame.height > maxDim) {
                val ratio = frame.width.toFloat() / frame.height.toFloat()
                val targetW: Int
                val targetH: Int
                if (ratio >= 1f) {
                    targetW = maxDim
                    targetH = (maxDim / ratio).toInt().coerceAtLeast(1)
                } else {
                    targetH = maxDim
                    targetW = (maxDim * ratio).toInt().coerceAtLeast(1)
                }
                Bitmap.createScaledBitmap(frame, targetW, targetH, true).also {
                    if (it != frame) frame.recycle()
                }
            } else {
                frame
            }
            FileOutputStream(thumbFile).use { out ->
                scaled.compress(Bitmap.CompressFormat.JPEG, 82, out)
            }
            scaled.recycle()
            thumbFile
        } catch (_: Throwable) {
            null
        } finally {
            runCatching { retriever.release() }
        }
    }

    fun getVideoDurationMs(file: File): Long {
        if (!file.exists() || file.length() == 0L) return 0L
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } catch (_: Throwable) {
            0L
        } finally {
            runCatching { retriever.release() }
        }
    }

    fun listVaultMedia(context: Context): List<Map<String, Any?>> {
        val vaultDir = getVaultDir(context)
        val files = vaultDir.listFiles { file ->
            file.isFile && !file.name.startsWith(".") && (
                file.name.endsWith(".jpg", ignoreCase = true) ||
                file.name.endsWith(".jpeg", ignoreCase = true) ||
                file.name.endsWith(".mp4", ignoreCase = true)
            )
        } ?: return emptyList()

        return files
            .sortedByDescending { it.lastModified() }
            .map { file ->
                val isVideo = file.name.endsWith(".mp4", ignoreCase = true)
                var thumbPath: String? = null
                var durationMs = 0L
                if (isVideo) {
                    val thumb = getThumbFileForVideo(context, file)
                    if (!thumb.exists()) {
                        generateVideoThumbnail(context, file)
                    }
                    if (thumb.exists()) {
                        thumbPath = thumb.absolutePath
                    }
                    durationMs = getVideoDurationMs(file)
                }
                mapOf(
                    "path" to file.absolutePath,
                    "name" to file.name,
                    "isVideo" to isVideo,
                    "sizeBytes" to file.length(),
                    "modifiedAtMs" to file.lastModified(),
                    "durationMs" to durationMs,
                    "thumbnailPath" to thumbPath,
                )
            }
    }

    private fun isInsideVault(context: Context, target: File): Boolean {
        return runCatching {
            val vaultCanonical = getVaultDir(context).canonicalPath
            val targetCanonical = target.canonicalPath
            targetCanonical.startsWith("$vaultCanonical${File.separator}")
        }.getOrDefault(false)
    }

    fun deleteMedia(context: Context, path: String): Boolean {
        val target = File(path)
        if (!isInsideVault(context, target)) return false
        val thumb = getThumbFileForVideo(context, target)
        if (thumb.exists()) {
            runCatching { thumb.delete() }
        }
        return target.exists() && target.delete()
    }

    fun wipeAllMedia(context: Context) {
        val vaultDir = getVaultDir(context)
        vaultDir.listFiles()?.forEach { child ->
            if (child.name == NOMEDIA_NAME) return@forEach
            if (child.isDirectory) {
                child.deleteRecursively()
            } else {
                child.delete()
            }
        }
        getVaultDir(context)
        getThumbsDir(context)
    }

    fun exportToGallery(context: Context, path: String, isVideo: Boolean): Boolean {
        val source = File(path)
        if (!source.exists() || !isInsideVault(context, source)) return false

        val mimeType = if (isVideo) "video/mp4" else "image/jpeg"
        val collection = if (isVideo) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            }
        } else {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            }
        }

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, source.name)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DCIM}/XBrowser")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
        }

        val resolver = context.contentResolver
        val uri = resolver.insert(collection, values) ?: return false
        return try {
            resolver.openOutputStream(uri)?.use { out ->
                source.inputStream().use { input ->
                    input.copyTo(out)
                }
            } ?: throw IllegalStateException("Unable to open MediaStore output stream")

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val update = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                resolver.update(uri, update, null, null)
            }
            true
        } catch (_: Throwable) {
            runCatching { resolver.delete(uri, null, null) }
            false
        }
    }
}

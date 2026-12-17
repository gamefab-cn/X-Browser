/// Live status of the native Android background camera service.
class RecordingStatus {
  const RecordingStatus({
    this.isRecording = false,
    this.startedAtMs = 0,
    this.durationSec = 0,
    this.fileSizeBytes = 0,
    this.currentFilePath,
    this.lensFacing = 'back',
    this.quality = 'hd',
    this.enableAudio = true,
    this.eventType,
    this.savedPath,
    this.error,
  });

  factory RecordingStatus.fromMap(Map<Object?, Object?> map) {
    return RecordingStatus(
      isRecording: (map['isRecording'] as bool?) ?? false,
      startedAtMs: ((map['startedAtMs'] as num?) ?? 0).toInt(),
      durationSec: ((map['durationSec'] as num?) ?? 0).toInt(),
      fileSizeBytes: ((map['fileSizeBytes'] as num?) ?? 0).toInt(),
      currentFilePath: map['currentFilePath'] as String?,
      lensFacing: (map['lensFacing'] as String?) ?? 'back',
      quality: (map['quality'] as String?) ?? 'hd',
      enableAudio: (map['enableAudio'] as bool?) ?? true,
      eventType: map['type'] as String?,
      savedPath: map['savedPath'] as String?,
      error: map['error'] as String?,
    );
  }

  final bool isRecording;
  final int startedAtMs;
  final int durationSec;
  final int fileSizeBytes;
  final String? currentFilePath;
  final String lensFacing;
  final String quality;
  final bool enableAudio;
  final String? eventType;
  final String? savedPath;
  final String? error;

  String get formattedDuration {
    final hours = durationSec ~/ 3600;
    final minutes = (durationSec % 3600) ~/ 60;
    final seconds = durationSec % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedSize {
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class CameraPreviewInfo {
  const CameraPreviewInfo({
    required this.textureId,
    required this.width,
    required this.height,
    required this.sensorRotation,
  });

  factory CameraPreviewInfo.fromMap(Map<Object?, Object?> map) {
    return CameraPreviewInfo(
      textureId: ((map['textureId'] as num?) ?? -1).toInt(),
      width: ((map['width'] as num?) ?? 1280).toInt(),
      height: ((map['height'] as num?) ?? 720).toInt(),
      sensorRotation: ((map['sensorRotation'] as num?) ?? 90).toInt(),
    );
  }

  final int textureId;
  final int width;
  final int height;
  final int sensorRotation;

  double get displayAspectRatio {
    if (width <= 0 || height <= 0) return 3 / 4;
    if (sensorRotation == 90 || sensorRotation == 270) {
      return height / width;
    }
    return width / height;
  }
}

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
    this.nightMode = false,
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
      nightMode: (map['nightMode'] as bool?) ?? false,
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
  final bool nightMode;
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

class VideoResolutionOption {
  const VideoResolutionOption({
    required this.key,
    required this.label,
    required this.width,
    required this.height,
    required this.displayText,
  });

  factory VideoResolutionOption.fromMap(Map<Object?, Object?> map) {
    final key = (map['key'] as String?) ?? 'hd';
    final label = (map['label'] as String?) ?? '720P';
    final width = ((map['width'] as num?) ?? 1280).toInt();
    final height = ((map['height'] as num?) ?? 720).toInt();
    final displayText =
        (map['displayText'] as String?) ?? '$label ($width×$height)';
    return VideoResolutionOption(
      key: key,
      label: label,
      width: width,
      height: height,
      displayText: displayText,
    );
  }

  final String key;
  final String label;
  final int width;
  final int height;
  final String displayText;

  static const List<VideoResolutionOption> defaultFallbackOptions = [
    VideoResolutionOption(
      key: 'sd',
      label: '480P',
      width: 720,
      height: 480,
      displayText: '480P (720×480)',
    ),
    VideoResolutionOption(
      key: 'hd',
      label: '720P',
      width: 1280,
      height: 720,
      displayText: '720P (1280×720)',
    ),
    VideoResolutionOption(
      key: 'fhd',
      label: '1080P',
      width: 1920,
      height: 1080,
      displayText: '1080P (1920×1080)',
    ),
  ];
}

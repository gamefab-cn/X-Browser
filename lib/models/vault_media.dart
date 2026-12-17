/// A photo or video file stored inside the app's private sandbox vault.
class VaultMedia {
  const VaultMedia({
    required this.path,
    required this.name,
    required this.isVideo,
    required this.sizeBytes,
    required this.modifiedAtMs,
    this.durationMs = 0,
    this.thumbnailPath,
  });

  factory VaultMedia.fromMap(Map<Object?, Object?> map) {
    return VaultMedia(
      path: (map['path'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      isVideo: (map['isVideo'] as bool?) ?? false,
      sizeBytes: ((map['sizeBytes'] as num?) ?? 0).toInt(),
      modifiedAtMs: ((map['modifiedAtMs'] as num?) ?? 0).toInt(),
      durationMs: ((map['durationMs'] as num?) ?? 0).toInt(),
      thumbnailPath: map['thumbnailPath'] as String?,
    );
  }

  final String path;
  final String name;
  final bool isVideo;
  final int sizeBytes;
  final int modifiedAtMs;
  final int durationMs;
  final String? thumbnailPath;

  DateTime get modifiedAt => DateTime.fromMillisecondsSinceEpoch(modifiedAtMs);

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (sizeBytes < 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String get formattedDuration {
    if (!isVideo || durationMs <= 0) return '';
    final totalSeconds = (durationMs / 1000).floor();
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:x_browser/models/recording_status.dart';
import 'package:x_browser/models/vault_media.dart';

/// Typed Dart wrapper over Android native CameraX foreground service & vault channels.
class NativeCameraService {
  static const MethodChannel _methodChannel =
      MethodChannel('com.xbrowser.app/camera_service');
  static const EventChannel _eventChannel =
      EventChannel('com.xbrowser.app/camera_events');

  Stream<RecordingStatus>? _statusStream;

  Stream<RecordingStatus> get statusStream {
    _statusStream ??= _eventChannel
        .receiveBroadcastStream()
        .handleError((_) {}, test: (e) => e is MissingPluginException)
        .where((event) => event is Map)
        .map((event) => RecordingStatus.fromMap(event as Map<Object?, Object?>));
    return _statusStream!;
  }

  Future<CameraPreviewInfo> startPreview({required String lensFacing}) async {
    final raw = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'startPreview',
      {'lensFacing': lensFacing},
    );
    if (raw == null) {
      throw PlatformException(
        code: 'PREVIEW_NULL',
        message: 'Native preview returned null.',
      );
    }
    return CameraPreviewInfo.fromMap(raw);
  }

  Future<void> stopPreview() async {
    try {
      await _methodChannel.invokeMethod<void>('stopPreview');
    } on PlatformException {
      // Ignore cleanup errors when Activity is already pausing.
    }
  }

  Future<VaultMedia> takePhoto({required String lensFacing}) async {
    final raw = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'takePhoto',
      {'lensFacing': lensFacing},
    );
    if (raw == null) {
      throw PlatformException(
        code: 'PHOTO_NULL',
        message: 'Native takePhoto returned null.',
      );
    }
    return VaultMedia(
      path: (raw['path'] as String?) ?? '',
      name: (raw['name'] as String?) ?? '',
      isVideo: false,
      sizeBytes: ((raw['sizeBytes'] as num?) ?? 0).toInt(),
      modifiedAtMs: ((raw['modifiedAtMs'] as num?) ?? 0).toInt(),
    );
  }

  Future<bool> startVideoRecording({
    required String lensFacing,
    required String quality,
    required bool enableAudio,
    bool nightMode = false,
  }) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'startVideoRecording',
      {
        'lensFacing': lensFacing,
        'quality': quality,
        'enableAudio': enableAudio,
        'nightMode': nightMode,
      },
    );
    return ok ?? false;
  }

  Future<bool> stopVideoRecording() async {
    final ok = await _methodChannel.invokeMethod<bool>('stopVideoRecording');
    return ok ?? false;
  }

  Future<RecordingStatus> getRecordingStatus() async {
    try {
      final raw = await _methodChannel
          .invokeMapMethod<Object?, Object?>('getRecordingStatus');
      if (raw == null) return const RecordingStatus();
      return RecordingStatus.fromMap(raw);
    } on MissingPluginException {
      return const RecordingStatus();
    }
  }

  Future<List<VaultMedia>> listMedia() async {
    try {
      final raw = await _methodChannel.invokeListMethod<Object?>('listMedia');
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(VaultMedia.fromMap)
          .toList();
    } on MissingPluginException {
      return const [];
    }
  }

  Future<bool> deleteMedia(String path) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'deleteMedia',
      {'path': path},
    );
    return ok ?? false;
  }

  Future<bool> wipeAllMedia() async {
    final ok = await _methodChannel.invokeMethod<bool>('wipeAllMedia');
    return ok ?? false;
  }

  Future<bool> exportToGallery(VaultMedia media) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'exportToGallery',
      {'path': media.path, 'isVideo': media.isVideo},
    );
    return ok ?? false;
  }

  Future<String> getVaultPath() async {
    try {
      final path = await _methodChannel.invokeMethod<String>('getVaultPath');
      return path ?? '';
    } on MissingPluginException {
      return '';
    }
  }

  Future<void> setSecureFlag(bool enabled) async {
    try {
      await _methodChannel.invokeMethod<bool>(
        'setSecureFlag',
        {'enabled': enabled},
      );
    } on MissingPluginException {
      // Ignored in widget tests or non-Android environments.
    }
  }

  Future<bool> isBatteryOptimizationIgnored() async {
    try {
      final ok = await _methodChannel
          .invokeMethod<bool>('isBatteryOptimizationIgnored');
      return ok ?? true;
    } on MissingPluginException {
      return true;
    }
  }

  Future<void> requestIgnoreBatteryOptimization() async {
    try {
      await _methodChannel.invokeMethod<bool>(
        'requestIgnoreBatteryOptimization',
      );
    } on MissingPluginException {
      // Ignored in widget tests.
    }
  }

  Future<void> syncVolumeKeyConfig({
    required bool enabled,
    required String lensFacing,
    required String quality,
    required bool enableAudio,
    required bool nightMode,
  }) async {
    try {
      await _methodChannel.invokeMethod<bool>(
        'syncVolumeKeyConfig',
        {
          'enabled': enabled,
          'lensFacing': lensFacing,
          'quality': quality,
          'enableAudio': enableAudio,
          'nightMode': nightMode,
        },
      );
    } on MissingPluginException {
      // Ignored in widget tests.
    }
  }

  Future<List<VideoResolutionOption>> getSupportedVideoResolutions({
    required String lensFacing,
  }) async {
    try {
      final raw = await _methodChannel.invokeListMethod<Object?>(
        'getSupportedVideoResolutions',
        {'lensFacing': lensFacing},
      );
      if (raw == null || raw.isEmpty) {
        return VideoResolutionOption.defaultFallbackOptions;
      }
      final parsed = raw
          .whereType<Map<Object?, Object?>>()
          .map(VideoResolutionOption.fromMap)
          .toList();
      return parsed.isEmpty
          ? VideoResolutionOption.defaultFallbackOptions
          : parsed;
    } on MissingPluginException {
      return VideoResolutionOption.defaultFallbackOptions;
    }
  }

  Future<void> setNightMode(bool enabled) async {
    try {
      await _methodChannel.invokeMethod<bool>(
        'setNightMode',
        {'enabled': enabled},
      );
    } on MissingPluginException {
      // Ignored in widget tests.
    }
  }

  Future<bool> isAccessibilityServiceEnabled() async {
    try {
      final ok = await _methodChannel
          .invokeMethod<bool>('isAccessibilityServiceEnabled');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openAccessibilitySettings() async {
    try {
      await _methodChannel.invokeMethod<bool>('openAccessibilitySettings');
    } on MissingPluginException {
      // Ignored in widget tests.
    }
  }
}

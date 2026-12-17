/// User-configurable security, disguise, and recording preferences.
class AppSettings {
  const AppSettings({
    this.autoLockSeconds = 0,
    this.biometricEnabled = false,
    this.secureFlagEnabled = true,
    this.globalSecureFlag = false,
    this.defaultLens = 'back',
    this.defaultQuality = 'hd',
    this.enableAudio = true,
    this.volumeKeyEnabled = true,
    this.nightModeEnabled = false,
  });

  /// 0 = lock immediately on pause, 30 / 60 = grace seconds, -1 = never auto-lock.
  final int autoLockSeconds;
  final bool biometricEnabled;
  final bool secureFlagEnabled;
  final bool globalSecureFlag;
  final String defaultLens;
  final String defaultQuality;
  final bool enableAudio;
  final bool volumeKeyEnabled;
  final bool nightModeEnabled;

  AppSettings copyWith({
    int? autoLockSeconds,
    bool? biometricEnabled,
    bool? secureFlagEnabled,
    bool? globalSecureFlag,
    String? defaultLens,
    String? defaultQuality,
    bool? enableAudio,
    bool? volumeKeyEnabled,
    bool? nightModeEnabled,
  }) {
    return AppSettings(
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      secureFlagEnabled: secureFlagEnabled ?? this.secureFlagEnabled,
      globalSecureFlag: globalSecureFlag ?? this.globalSecureFlag,
      defaultLens: defaultLens ?? this.defaultLens,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      enableAudio: enableAudio ?? this.enableAudio,
      volumeKeyEnabled: volumeKeyEnabled ?? this.volumeKeyEnabled,
      nightModeEnabled: nightModeEnabled ?? this.nightModeEnabled,
    );
  }
}

import 'package:shared_preferences/shared_preferences.dart';
import 'package:x_browser/models/app_settings.dart';

class SettingsService {
  SettingsService({SharedPreferences? prefs}) : _injectedPrefs = prefs;

  static const _kAutoLockSeconds = 'xb_auto_lock_seconds';
  static const _kBiometricEnabled = 'xb_biometric_enabled';
  static const _kSecureFlagEnabled = 'xb_secure_flag_enabled';
  static const _kGlobalSecureFlag = 'xb_global_secure_flag';
  static const _kDefaultLens = 'xb_default_lens';
  static const _kDefaultQuality = 'xb_default_quality';
  static const _kEnableAudio = 'xb_enable_audio';
  static const _kVolumeKeyEnabled = 'xb_volume_key_enabled';
  static const _kNightModeEnabled = 'xb_night_mode_enabled';

  final SharedPreferences? _injectedPrefs;

  Future<SharedPreferences> _getPrefs() async {
    return _injectedPrefs ?? SharedPreferences.getInstance();
  }

  Future<AppSettings> load() async {
    final prefs = await _getPrefs();
    return AppSettings(
      autoLockSeconds: prefs.getInt(_kAutoLockSeconds) ?? 0,
      biometricEnabled: prefs.getBool(_kBiometricEnabled) ?? false,
      secureFlagEnabled: prefs.getBool(_kSecureFlagEnabled) ?? true,
      globalSecureFlag: prefs.getBool(_kGlobalSecureFlag) ?? false,
      defaultLens: prefs.getString(_kDefaultLens) ?? 'back',
      defaultQuality: prefs.getString(_kDefaultQuality) ?? 'hd',
      enableAudio: prefs.getBool(_kEnableAudio) ?? true,
      volumeKeyEnabled: prefs.getBool(_kVolumeKeyEnabled) ?? true,
      nightModeEnabled: prefs.getBool(_kNightModeEnabled) ?? false,
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await _getPrefs();
    await prefs.setInt(_kAutoLockSeconds, settings.autoLockSeconds);
    await prefs.setBool(_kBiometricEnabled, settings.biometricEnabled);
    await prefs.setBool(_kSecureFlagEnabled, settings.secureFlagEnabled);
    await prefs.setBool(_kGlobalSecureFlag, settings.globalSecureFlag);
    await prefs.setString(_kDefaultLens, settings.defaultLens);
    await prefs.setString(_kDefaultQuality, settings.defaultQuality);
    await prefs.setBool(_kEnableAudio, settings.enableAudio);
    await prefs.setBool(_kVolumeKeyEnabled, settings.volumeKeyEnabled);
    await prefs.setBool(_kNightModeEnabled, settings.nightModeEnabled);
  }
}

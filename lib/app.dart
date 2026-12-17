import 'package:material_ui/material_ui.dart';
import 'package:x_browser/models/app_settings.dart';
import 'package:x_browser/screens/browser/x_browser_screen.dart';
import 'package:x_browser/screens/setup_pin_screen.dart';
import 'package:x_browser/screens/vault/private_home_screen.dart';
import 'package:x_browser/services/auth_service.dart';
import 'package:x_browser/services/native_camera_service.dart';
import 'package:x_browser/services/settings_service.dart';

enum _AppRouteState {
  loading,
  setupPin,
  browserDisguise,
  privateVault,
}

class XBrowserApp extends StatefulWidget {
  const XBrowserApp({
    super.key,
    this.authService,
    this.settingsService,
    this.cameraService,
  });

  final AuthService? authService;
  final SettingsService? settingsService;
  final NativeCameraService? cameraService;

  @override
  State<XBrowserApp> createState() => _XBrowserAppState();
}

class _XBrowserAppState extends State<XBrowserApp> with WidgetsBindingObserver {
  late final AuthService _authService;
  late final SettingsService _settingsService;
  late final NativeCameraService _cameraService;

  _AppRouteState _state = _AppRouteState.loading;
  AppSettings _settings = const AppSettings();
  bool _autoLockSuppressed = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authService = widget.authService ?? AuthService();
    _settingsService = widget.settingsService ?? SettingsService();
    _cameraService = widget.cameraService ?? NativeCameraService();
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final settings = await _settingsService.load();
    final hasPin = await _authService.hasPin();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _state = hasPin ? _AppRouteState.browserDisguise : _AppRouteState.setupPin;
    });
    await _syncSecureFlag();
    await _syncNativeConfig(settings);
  }

  Future<void> _syncNativeConfig(AppSettings settings) async {
    await _cameraService.syncVolumeKeyConfig(
      enabled: settings.volumeKeyEnabled,
      lensFacing: settings.defaultLens,
      quality: settings.defaultQuality,
      enableAudio: settings.enableAudio,
      nightMode: settings.nightModeEnabled,
    );
  }

  Future<void> _toggleNightMode(bool enabled) async {
    final updated = _settings.copyWith(nightModeEnabled: enabled);
    await _updateSettings(updated);
    await _cameraService.setNightMode(enabled);
  }

  Future<void> _syncSecureFlag() async {
    final shouldSecure = _state == _AppRouteState.privateVault
        ? _settings.secureFlagEnabled
        : _settings.globalSecureFlag;
    await _cameraService.setSecureFlag(shouldSecure);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_state != _AppRouteState.privateVault) return;
    if (_autoLockSuppressed) return;

    if (state == AppLifecycleState.paused) {
      if (_settings.autoLockSeconds == 0) {
        _lockToBrowser();
      } else if (_settings.autoLockSeconds > 0) {
        _pausedAt = DateTime.now();
      }
    } else if (state == AppLifecycleState.resumed && _pausedAt != null) {
      final elapsed = DateTime.now().difference(_pausedAt!).inSeconds;
      _pausedAt = null;
      if (_settings.autoLockSeconds > 0 &&
          elapsed >= _settings.autoLockSeconds) {
        _lockToBrowser();
      }
    }
  }

  void _lockToBrowser() {
    if (!mounted) return;
    setState(() {
      _pausedAt = null;
      _state = _AppRouteState.browserDisguise;
    });
    _syncSecureFlag();
  }

  void _unlockVault() {
    if (!mounted) return;
    setState(() {
      _pausedAt = null;
      _state = _AppRouteState.privateVault;
    });
    _syncSecureFlag();
  }

  Future<void> _updateSettings(AppSettings updated) async {
    setState(() => _settings = updated);
    await _settingsService.save(updated);
    await _syncSecureFlag();
    await _syncNativeConfig(updated);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'X Browser',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1A73E8),
        useMaterial3: true,
      ),
      home: _buildCurrentScreen(),
    );
  }

  Widget _buildCurrentScreen() {
    switch (_state) {
      case _AppRouteState.loading:
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      case _AppRouteState.setupPin:
        return SetupPinScreen(
          authService: _authService,
          onSetupComplete: () {
            setState(() => _state = _AppRouteState.browserDisguise);
            _syncSecureFlag();
          },
        );
      case _AppRouteState.browserDisguise:
        return XBrowserScreen(
          authService: _authService,
          biometricEnabled: _settings.biometricEnabled,
          nightModeEnabled: _settings.nightModeEnabled,
          onToggleNightMode: _toggleNightMode,
          onUnlocked: _unlockVault,
          onSuppressedChanged: (v) => _autoLockSuppressed = v,
        );
      case _AppRouteState.privateVault:
        return PrivateHomeScreen(
          authService: _authService,
          cameraService: _cameraService,
          settings: _settings,
          onSettingsChanged: _updateSettings,
          onSuppressedChanged: (v) => _autoLockSuppressed = v,
          onLockToBrowser: _lockToBrowser,
        );
    }
  }
}

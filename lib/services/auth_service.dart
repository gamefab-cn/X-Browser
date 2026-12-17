import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Handles salted PIN hashing, verification, and optional biometric authentication.
class AuthService {
  AuthService({
    SharedPreferences? prefs,
    LocalAuthentication? localAuth,
  })  : _injectedPrefs = prefs,
        _localAuth = localAuth ?? LocalAuthentication();

  static const String _keyPinHash = 'xb_pin_hash_v1';
  static const String _keyPinSalt = 'xb_pin_salt_v1';
  static const int _hashIterations = 10000;

  final SharedPreferences? _injectedPrefs;
  final LocalAuthentication _localAuth;

  Future<SharedPreferences> _getPrefs() async {
    return _injectedPrefs ?? SharedPreferences.getInstance();
  }

  static bool isValidPinFormat(String pin) {
    return RegExp(r'^\d{4,6}$').hasMatch(pin);
  }

  /// Extracts a candidate PIN if the user typed `1234` or `#1234` in the browser bar.
  static String? extractBrowserTriggerPin(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.startsWith('#') ? trimmed.substring(1) : trimmed;
    if (!isValidPinFormat(normalized)) return null;
    return normalized;
  }

  Future<bool> hasPin() async {
    final prefs = await _getPrefs();
    final hash = prefs.getString(_keyPinHash);
    final salt = prefs.getString(_keyPinSalt);
    return hash != null && hash.isNotEmpty && salt != null && salt.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits.');
    }
    final prefs = await _getPrefs();
    final salt = _generateSalt();
    final hash = _deriveHash(pin, salt);
    await prefs.setString(_keyPinSalt, salt);
    await prefs.setString(_keyPinHash, hash);
  }

  Future<bool> verifyPin(String pin) async {
    if (!isValidPinFormat(pin)) return false;
    final prefs = await _getPrefs();
    final salt = prefs.getString(_keyPinSalt);
    final expectedHash = prefs.getString(_keyPinHash);
    if (salt == null || expectedHash == null) return false;
    final actualHash = _deriveHash(pin, salt);
    return _constantTimeEquals(actualHash, expectedHash);
  }

  Future<bool> changePin(String oldPin, String newPin) async {
    final valid = await verifyPin(oldPin);
    if (!valid) return false;
    await setPin(newPin);
    return true;
  }

  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      if (!canCheck && !isSupported) return false;
      final enrolled = await _localAuth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: '验证身份以进入私密空间',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _deriveHash(String pin, String salt) {
    List<int> digestBytes = utf8.encode('$salt:$pin');
    for (var i = 0; i < _hashIterations; i++) {
      digestBytes = sha256.convert(digestBytes).bytes;
    }
    return base64UrlEncode(digestBytes);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_profile.dart';

/// Backend abstraction for persisting a non-transferable, device-only profile
/// across app uninstall and reinstall cycles.
abstract class DeviceVaultBackend {
  Future<String?> getDeviceFingerprint();
  Future<String?> readDeviceProfileJson();
  Future<bool> writeDeviceProfileJson(String profileJson);
  Future<bool> clearDeviceProfile();
}

/// In-memory backend used in unit and widget tests to simulate device persistence
/// across uninstall/reinstall cycles without native platform channels.
class InMemoryDeviceVaultBackend implements DeviceVaultBackend {
  InMemoryDeviceVaultBackend({
    this.fingerprint = 'test_hardware_fingerprint_88ab99cd',
    String? initialProfileJson,
  }) : _profileJson = initialProfileJson;

  final String fingerprint;
  String? _profileJson;

  @override
  Future<String?> getDeviceFingerprint() async => fingerprint;

  @override
  Future<String?> readDeviceProfileJson() async => _profileJson;

  @override
  Future<bool> writeDeviceProfileJson(String profileJson) async {
    _profileJson = profileJson;
    return true;
  }

  @override
  Future<bool> clearDeviceProfile() async {
    _profileJson = null;
    return true;
  }
}

/// Production backend communicating with:
/// - **Android**: Google Play Services Blockstore (`shouldBackupToCloud = false`)
///   + Widevine hardware fingerprint (`MainActivity.kt`).
/// - **iOS**: Secure Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`)
///   (`AppDelegate.swift`).
/// - **Web / Safari PWA fallback**: Separate persistent `SharedPreferences` vault
///   key so reinstall recognition also works during browser/PWA testing.
class PlatformDeviceVaultBackend implements DeviceVaultBackend {
  PlatformDeviceVaultBackend({this.fallbackPrefs});

  static const MethodChannel _channel = MethodChannel(
    'com.vibedeck/device_vault',
  );
  static const String webVaultKey = 'vibedeck_web_hardware_vault_v1';
  static const String webFingerprintKey = 'vibedeck_web_hardware_fp_v1';
  static const Duration _channelTimeout = Duration(seconds: 2);

  final SharedPreferences? fallbackPrefs;

  bool get _supportsNativeChannel =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<String?> getDeviceFingerprint() async {
    if (_supportsNativeChannel) {
      try {
        final fp = await _channel
            .invokeMethod<String>('getDeviceFingerprint')
            .timeout(_channelTimeout);
        if (fp != null && fp.isNotEmpty) return fp;
      } catch (error) {
        debugPrint('DeviceVault getDeviceFingerprint fallback: $error');
      }
    }
    final prefs = fallbackPrefs;
    if (prefs == null) return null;
    var cached = prefs.getString(webFingerprintKey);
    if (cached == null || cached.isEmpty) {
      final rng = math.Random.secure();
      cached = List.generate(
        16,
        (_) => rng.nextInt(16).toRadixString(16),
      ).join();
      try {
        await prefs.setString(webFingerprintKey, cached);
      } catch (_) {}
    }
    return cached;
  }

  @override
  Future<String?> readDeviceProfileJson() async {
    if (_supportsNativeChannel) {
      try {
        final raw = await _channel
            .invokeMethod<String>('readDeviceProfile')
            .timeout(_channelTimeout);
        if (raw != null && raw.isNotEmpty) return raw;
      } catch (error) {
        debugPrint('DeviceVault readDeviceProfile fallback: $error');
      }
    }
    try {
      final raw = fallbackPrefs?.getString(webVaultKey);
      return (raw == null || raw.isEmpty) ? null : raw;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> writeDeviceProfileJson(String profileJson) async {
    var wroteNative = false;
    if (_supportsNativeChannel) {
      try {
        wroteNative =
            await _channel
                .invokeMethod<bool>('writeDeviceProfile', {
                  'profileJson': profileJson,
                })
                .timeout(_channelTimeout) ??
            false;
      } catch (error) {
        debugPrint('DeviceVault writeDeviceProfile fallback: $error');
      }
    }
    final prefs = fallbackPrefs;
    if (prefs != null) {
      try {
        await prefs.setString(webVaultKey, profileJson);
        return true;
      } catch (_) {}
    }
    return wroteNative;
  }

  @override
  Future<bool> clearDeviceProfile() async {
    var clearedNative = false;
    if (_supportsNativeChannel) {
      try {
        clearedNative =
            await _channel
                .invokeMethod<bool>('clearDeviceProfile')
                .timeout(_channelTimeout) ??
            false;
      } catch (_) {}
    }
    final prefs = fallbackPrefs;
    if (prefs != null) {
      try {
        await prefs.remove(webVaultKey);
        return true;
      } catch (_) {}
    }
    return clearedNative;
  }
}

/// High-level service exposing a human-friendly hardware device tag
/// (`VD-XXXX-XXXX`) and device-only profile persistence.
class DeviceVaultService {
  DeviceVaultService(this._backend);

  final DeviceVaultBackend _backend;
  String? _cachedTag;

  static String formatDeviceTag(String? fingerprint) {
    if (fingerprint == null || fingerprint.trim().isEmpty) {
      return 'VD-LOCAL-0001';
    }
    final clean = fingerprint
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase()
        .padRight(8, '0');
    return 'VD-${clean.substring(0, 4)}-${clean.substring(4, 8)}';
  }

  Future<String> getDeviceTag() async {
    if (_cachedTag != null) return _cachedTag!;
    final fp = await _backend.getDeviceFingerprint();
    _cachedTag = formatDeviceTag(fp);
    return _cachedTag!;
  }

  Future<PlayerProfile?> readVaultProfile() async {
    final raw = await _backend.readDeviceProfileJson();
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PlayerProfile.fromJson(decoded);
      }
      if (decoded is Map) {
        return PlayerProfile.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (error) {
      debugPrint('DeviceVault decode warning: $error');
    }
    return null;
  }

  Future<bool> writeVaultProfile(PlayerProfile profile) async {
    try {
      return await _backend.writeDeviceProfileJson(
        jsonEncode(profile.toJson()),
      );
    } catch (error) {
      debugPrint('DeviceVault write warning: $error');
      return false;
    }
  }

  Future<bool> clearVault() => _backend.clearDeviceProfile();
}

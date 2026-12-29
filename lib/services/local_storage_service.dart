import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/web_bridge.dart';
import '../models/sync_envelope.dart';

class SyncSettings {
  const SyncSettings({
    this.cloudOnlyStorage = kIsWeb,
    this.googleDriveEnabled = false,
    this.googleDriveClientId = '',
    this.googleDriveLocalFolderPath = '',
    this.oneDriveEnabled = false,
    this.oneDriveClientId = '',
    this.oneDriveTenantId = 'consumers',
    this.oneDriveLocalFolderPath = '',
    this.iCloudEnabled = false,
    this.iCloudWindowsFolderPath = '',
    this.autoSyncOnEdit = true,
    this.pollIntervalSeconds = 15,
  });

  /// When true, CardFlow NEVER saves financial records to local browser/device storage;
  /// data lives strictly in Google Drive / OneDrive only.
  final bool cloudOnlyStorage;

  final bool googleDriveEnabled;
  final String googleDriveClientId;
  final String googleDriveLocalFolderPath;

  final bool oneDriveEnabled;
  final String oneDriveClientId;
  final String oneDriveTenantId;
  final String oneDriveLocalFolderPath;

  final bool iCloudEnabled;
  final String iCloudWindowsFolderPath;

  final bool autoSyncOnEdit;
  final int pollIntervalSeconds;

  SyncSettings copyWith({
    bool? cloudOnlyStorage,
    bool? googleDriveEnabled,
    String? googleDriveClientId,
    String? googleDriveLocalFolderPath,
    bool? oneDriveEnabled,
    String? oneDriveClientId,
    String? oneDriveTenantId,
    String? oneDriveLocalFolderPath,
    bool? iCloudEnabled,
    String? iCloudWindowsFolderPath,
    bool? autoSyncOnEdit,
    int? pollIntervalSeconds,
  }) {
    return SyncSettings(
      cloudOnlyStorage: cloudOnlyStorage ?? this.cloudOnlyStorage,
      googleDriveEnabled: googleDriveEnabled ?? this.googleDriveEnabled,
      googleDriveClientId: googleDriveClientId ?? this.googleDriveClientId,
      googleDriveLocalFolderPath: googleDriveLocalFolderPath ?? this.googleDriveLocalFolderPath,
      oneDriveEnabled: oneDriveEnabled ?? this.oneDriveEnabled,
      oneDriveClientId: oneDriveClientId ?? this.oneDriveClientId,
      oneDriveTenantId: oneDriveTenantId ?? this.oneDriveTenantId,
      oneDriveLocalFolderPath: oneDriveLocalFolderPath ?? this.oneDriveLocalFolderPath,
      iCloudEnabled: iCloudEnabled ?? this.iCloudEnabled,
      iCloudWindowsFolderPath: iCloudWindowsFolderPath ?? this.iCloudWindowsFolderPath,
      autoSyncOnEdit: autoSyncOnEdit ?? this.autoSyncOnEdit,
      pollIntervalSeconds: pollIntervalSeconds ?? this.pollIntervalSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
        'cloudOnlyStorage': cloudOnlyStorage,
        'googleDriveEnabled': googleDriveEnabled,
        'googleDriveClientId': googleDriveClientId,
        'googleDriveLocalFolderPath': googleDriveLocalFolderPath,
        'oneDriveEnabled': oneDriveEnabled,
        'oneDriveClientId': oneDriveClientId,
        'oneDriveTenantId': oneDriveTenantId,
        'oneDriveLocalFolderPath': oneDriveLocalFolderPath,
        'iCloudEnabled': iCloudEnabled,
        'iCloudWindowsFolderPath': iCloudWindowsFolderPath,
        'autoSyncOnEdit': autoSyncOnEdit,
        'pollIntervalSeconds': pollIntervalSeconds,
      };

  factory SyncSettings.fromJson(Map<String, dynamic> json) => SyncSettings(
        cloudOnlyStorage: json['cloudOnlyStorage'] is bool
            ? json['cloudOnlyStorage'] as bool
            : kIsWeb,
        googleDriveEnabled: json['googleDriveEnabled'] == true,
        googleDriveClientId: (json['googleDriveClientId'] ?? '').toString(),
        googleDriveLocalFolderPath: (json['googleDriveLocalFolderPath'] ?? '').toString(),
        oneDriveEnabled: json['oneDriveEnabled'] == true,
        oneDriveClientId: (json['oneDriveClientId'] ?? '').toString(),
        oneDriveTenantId: (json['oneDriveTenantId'] ?? 'consumers').toString(),
        oneDriveLocalFolderPath: (json['oneDriveLocalFolderPath'] ?? '').toString(),
        iCloudEnabled: json['iCloudEnabled'] == true,
        iCloudWindowsFolderPath: (json['iCloudWindowsFolderPath'] ?? '').toString(),
        autoSyncOnEdit: json['autoSyncOnEdit'] != false,
        pollIntervalSeconds: (json['pollIntervalSeconds'] is num)
            ? (json['pollIntervalSeconds'] as num).round().clamp(5, 300)
            : 15,
      );
}

/// Cross-platform Hive storage service for Web, iOS, iPadOS, and Windows.
/// Honors `cloudOnlyStorage`: when enabled, no financial envelope is ever persisted locally.
class LocalStorageService {
  static const String _boxName = 'cardflow_2027_store';
  static const String _envelopeKey = 'envelope_v2';
  static const String _deviceIdKey = 'device_id';
  static const String _syncSettingsKey = 'sync_settings_v2';

  Box<String>? _box;
  final Map<String, String> _memoryFallback = {};
  final bool _inMemory;

  LocalStorageService({bool inMemory = false}) : _inMemory = inMemory;

  Future<void> init() async {
    if (_inMemory) return;
    await Hive.initFlutter('cardflow_2027');
    _box = await Hive.openBox<String>(_boxName);
  }

  String _readRaw(String key) {
    if (_inMemory || _box == null) return _memoryFallback[key] ?? '';
    return _box!.get(key) ?? '';
  }

  Future<void> _writeRaw(String key, String value) async {
    if (_inMemory || _box == null) {
      _memoryFallback[key] = value;
      return;
    }
    await _box!.put(key, value);
  }

  Future<void> _deleteRaw(String key) async {
    if (_inMemory || _box == null) {
      _memoryFallback.remove(key);
      return;
    }
    await _box!.delete(key);
  }

  Future<String> getOrCreateDeviceId() async {
    final existing = _readRaw(_deviceIdKey);
    if (existing.isNotEmpty) return existing;
    final id = const Uuid().v4();
    await _writeRaw(_deviceIdKey, id);
    return id;
  }

  String resolveDeviceName() => resolvePlatformDeviceName();

  Future<SyncEnvelope> loadEnvelope() async {
    final deviceId = await getOrCreateDeviceId();
    final deviceName = resolveDeviceName();
    final settings = loadSyncSettings();
    if (settings.cloudOnlyStorage) {
      // Cloud-Only mode: ensure no local financial records exist; cloud pull hydrates on startup
      await clearEnvelope();
      return SyncEnvelope.empty(deviceId: deviceId, deviceName: deviceName);
    }

    final raw = _readRaw(_envelopeKey);
    if (raw.isEmpty) {
      return SyncEnvelope.empty(deviceId: deviceId, deviceName: deviceName);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SyncEnvelope.fromJson(
          decoded,
          fallbackDeviceId: deviceId,
          fallbackDeviceName: deviceName,
        );
      }
    } catch (_) {}
    return SyncEnvelope.empty(deviceId: deviceId, deviceName: deviceName);
  }

  Future<void> saveEnvelope(SyncEnvelope envelope) async {
    if (loadSyncSettings().cloudOnlyStorage) {
      // Cloud-Only mode: strictly never persist financial data locally
      await clearEnvelope();
      return;
    }
    await _writeRaw(_envelopeKey, jsonEncode(envelope.toJson()));
  }

  Future<void> clearEnvelope() async {
    await _deleteRaw(_envelopeKey);
  }

  SyncSettings loadSyncSettings() {
    final raw = _readRaw(_syncSettingsKey);
    if (raw.isEmpty) return const SyncSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SyncSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const SyncSettings();
  }

  Future<void> saveSyncSettings(SyncSettings settings) async {
    await _writeRaw(_syncSettingsKey, jsonEncode(settings.toJson()));
    if (settings.cloudOnlyStorage) {
      await clearEnvelope();
    }
  }
}

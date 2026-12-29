import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/sync_envelope.dart';

class SyncSettings {
  const SyncSettings({
    this.iCloudEnabled = false,
    this.iCloudWindowsFolderPath = '',
    this.oneDriveEnabled = false,
    this.oneDriveClientId = '',
    this.oneDriveTenantId = 'consumers',
    this.oneDriveLocalFolderPath = '',
    this.firebaseEnabled = false,
    this.autoSyncOnEdit = true,
    this.pollIntervalSeconds = 20,
  });

  final bool iCloudEnabled;
  final String iCloudWindowsFolderPath;
  final bool oneDriveEnabled;
  final String oneDriveClientId;
  final String oneDriveTenantId;
  final String oneDriveLocalFolderPath;
  final bool firebaseEnabled;
  final bool autoSyncOnEdit;
  final int pollIntervalSeconds;

  SyncSettings copyWith({
    bool? iCloudEnabled,
    String? iCloudWindowsFolderPath,
    bool? oneDriveEnabled,
    String? oneDriveClientId,
    String? oneDriveTenantId,
    String? oneDriveLocalFolderPath,
    bool? firebaseEnabled,
    bool? autoSyncOnEdit,
    int? pollIntervalSeconds,
  }) {
    return SyncSettings(
      iCloudEnabled: iCloudEnabled ?? this.iCloudEnabled,
      iCloudWindowsFolderPath: iCloudWindowsFolderPath ?? this.iCloudWindowsFolderPath,
      oneDriveEnabled: oneDriveEnabled ?? this.oneDriveEnabled,
      oneDriveClientId: oneDriveClientId ?? this.oneDriveClientId,
      oneDriveTenantId: oneDriveTenantId ?? this.oneDriveTenantId,
      oneDriveLocalFolderPath: oneDriveLocalFolderPath ?? this.oneDriveLocalFolderPath,
      firebaseEnabled: firebaseEnabled ?? this.firebaseEnabled,
      autoSyncOnEdit: autoSyncOnEdit ?? this.autoSyncOnEdit,
      pollIntervalSeconds: pollIntervalSeconds ?? this.pollIntervalSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
        'iCloudEnabled': iCloudEnabled,
        'iCloudWindowsFolderPath': iCloudWindowsFolderPath,
        'oneDriveEnabled': oneDriveEnabled,
        'oneDriveClientId': oneDriveClientId,
        'oneDriveTenantId': oneDriveTenantId,
        'oneDriveLocalFolderPath': oneDriveLocalFolderPath,
        'firebaseEnabled': firebaseEnabled,
        'autoSyncOnEdit': autoSyncOnEdit,
        'pollIntervalSeconds': pollIntervalSeconds,
      };

  factory SyncSettings.fromJson(Map<String, dynamic> json) => SyncSettings(
        iCloudEnabled: json['iCloudEnabled'] == true,
        iCloudWindowsFolderPath: (json['iCloudWindowsFolderPath'] ?? '').toString(),
        oneDriveEnabled: json['oneDriveEnabled'] == true,
        oneDriveClientId: (json['oneDriveClientId'] ?? '').toString(),
        oneDriveTenantId: (json['oneDriveTenantId'] ?? 'consumers').toString(),
        oneDriveLocalFolderPath: (json['oneDriveLocalFolderPath'] ?? '').toString(),
        firebaseEnabled: json['firebaseEnabled'] == true,
        autoSyncOnEdit: json['autoSyncOnEdit'] != false,
        pollIntervalSeconds: (json['pollIntervalSeconds'] is num)
            ? (json['pollIntervalSeconds'] as num).round().clamp(5, 300)
            : 20,
      );
}

/// Offline-first Hive storage service for iPhone, iPad, and Windows.
/// Also supports in-memory mode for unit/widget tests.
class LocalStorageService {
  static const String _boxName = 'cardflow_2027_store';
  static const String _envelopeKey = 'envelope_v2';
  static const String _deviceIdKey = 'device_id';
  static const String _syncSettingsKey = 'sync_settings_v1';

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

  String resolveDeviceName() {
    if (kIsWeb) return 'Web Browser';
    try {
      if (Platform.isIOS) return 'iPhone/iPad';
      if (Platform.isWindows) return 'Windows PC (${Platform.localHostname})';
      if (Platform.isMacOS) return 'Mac (${Platform.localHostname})';
      if (Platform.isLinux) return 'Linux (${Platform.localHostname})';
    } catch (_) {}
    return 'CardFlow Device';
  }

  Future<SyncEnvelope> loadEnvelope() async {
    final deviceId = await getOrCreateDeviceId();
    final deviceName = resolveDeviceName();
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
    } catch (_) {
      // Fallback to empty state if corrupted
    }
    return SyncEnvelope.empty(deviceId: deviceId, deviceName: deviceName);
  }

  Future<void> saveEnvelope(SyncEnvelope envelope) async {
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
  }
}

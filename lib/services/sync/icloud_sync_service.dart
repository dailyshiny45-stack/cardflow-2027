import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../models/sync_envelope.dart';
import 'sync_backend.dart';

/// Real-time iCloud sync service supporting:
/// 1) iPhone & iPad (iOS/iPadOS): native Swift MethodChannel/EventChannel using
///    NSFileManager ubiquity container + NSFileCoordinator + NSMetadataQuery.
/// 2) Windows (and macOS): watches the local iCloud Drive sync folder
///    (e.g. `%USERPROFILE%\iCloudDrive\CardFlow2027\cardflow_2027_state.json`)
///    via Directory.watch() for instant bidirectional sync with Apple devices.
class ICloudSyncService implements SyncBackend {
  static const MethodChannel _methodChannel = MethodChannel('com.cardflow.cardflow_2027/icloud');
  static const EventChannel _eventChannel = EventChannel('com.cardflow.cardflow_2027/icloud_events');
  static const String kSyncFileName = 'cardflow_2027_state.json';

  ICloudSyncService({String? windowsFolderPath}) : _customFolderPath = windowsFolderPath ?? '';

  String _customFolderPath;
  final _remoteController = StreamController<SyncEnvelope>.broadcast();
  StreamSubscription<dynamic>? _iosEventSub;
  StreamSubscription<FileSystemEvent>? _dirWatchSub;
  Timer? _debounceWatchTimer;
  String? _lastWrittenHash;

  @override
  SyncProviderType get type => SyncProviderType.iCloud;

  void updateCustomFolderPath(String path) {
    _customFolderPath = path;
  }

  /// Auto-detects iCloud Drive folder on Windows/macOS if the user did not specify one.
  static String? detectLocalICloudFolder() {
    if (kIsWeb) return null;
    try {
      if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'] ?? '';
        if (userProfile.isEmpty) return null;
        final candidates = [
          p.join(userProfile, 'iCloudDrive'),
          p.join(userProfile, 'iCloud Drive'),
        ];
        for (final dir in candidates) {
          if (Directory(dir).existsSync()) {
            return p.join(dir, 'CardFlow2027');
          }
        }
      } else if (Platform.isMacOS) {
        final home = Platform.environment['HOME'] ?? '';
        final mobileDocs = p.join(
          home,
          'Library',
          'Mobile Documents',
          'com~apple~CloudDocs',
        );
        if (Directory(mobileDocs).existsSync()) {
          return p.join(mobileDocs, 'CardFlow2027');
        }
      }
    } catch (_) {}
    return null;
  }

  String? get resolvedFolderPath {
    if (_customFolderPath.trim().isNotEmpty) return _customFolderPath.trim();
    return detectLocalICloudFolder();
  }

  bool get _useNativeIOS => !kIsWeb && Platform.isIOS;

  @override
  Future<bool> isAvailable() async {
    if (_useNativeIOS) {
      try {
        final available = await _methodChannel.invokeMethod<bool>('isAvailable');
        return available == true;
      } catch (_) {
        return false;
      }
    }
    final folder = resolvedFolderPath;
    return folder != null && folder.isNotEmpty;
  }

  @override
  Future<SyncEnvelope?> pull() async {
    if (_useNativeIOS) {
      try {
        final raw = await _methodChannel.invokeMethod<String>('readState', {
          'fileName': kSyncFileName,
        });
        if (raw == null || raw.trim().isEmpty) return null;
        return _decodeEnvelope(raw);
      } catch (_) {
        return null;
      }
    }

    final file = _resolveLocalFile();
    if (file == null || !await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      return _decodeEnvelope(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> push(SyncEnvelope envelope) async {
    final jsonStr = envelope.toPrettyJson();
    final digest = sha256.convert(utf8.encode(jsonStr)).toString();
    _lastWrittenHash = digest;

    if (_useNativeIOS) {
      await _methodChannel.invokeMethod<void>('writeState', {
        'fileName': kSyncFileName,
        'content': jsonStr,
      });
      return;
    }

    final file = _resolveLocalFile();
    if (file == null) {
      throw StateError('iCloud Drive 동기화 폴더를 찾을 수 없습니다. 폴더를 직접 지정해 주세요.');
    }
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonStr, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Stream<SyncEnvelope> watchRemoteChanges() {
    _startWatching();
    return _remoteController.stream;
  }

  void _startWatching() {
    if (_useNativeIOS) {
      if (_iosEventSub != null) return;
      try {
        _iosEventSub = _eventChannel.receiveBroadcastStream({'fileName': kSyncFileName}).listen(
          (event) {
            if (event is String && event.trim().isNotEmpty) {
              _emitIfRemote(event);
            }
          },
          onError: (_) {},
        );
      } catch (_) {}
      return;
    }

    if (_dirWatchSub != null) return;
    final folder = resolvedFolderPath;
    if (folder == null || folder.isEmpty) return;

    final dir = Directory(folder);
    try {
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      _dirWatchSub = dir.watch(events: FileSystemEvent.all).listen(
        (event) {
          final matchesTarget = event.path.endsWith(kSyncFileName) ||
              (event is FileSystemMoveEvent && (event.destination?.endsWith(kSyncFileName) ?? false));
          if (!matchesTarget) return;
          _debounceWatchTimer?.cancel();
          _debounceWatchTimer = Timer(const Duration(milliseconds: 300), () async {
            final file = File(p.join(folder, kSyncFileName));
            if (!await file.exists()) return;
            try {
              final raw = await file.readAsString();
              _emitIfRemote(raw);
            } catch (_) {}
          });
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  void _emitIfRemote(String raw) {
    final hash = sha256.convert(utf8.encode(raw)).toString();
    if (hash == _lastWrittenHash) return;
    final env = _decodeEnvelope(raw);
    if (env != null && !_remoteController.isClosed) {
      _remoteController.add(env);
    }
  }

  File? _resolveLocalFile() {
    final folder = resolvedFolderPath;
    if (folder == null || folder.isEmpty) return null;
    return File(p.join(folder, kSyncFileName));
  }

  SyncEnvelope? _decodeEnvelope(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SyncEnvelope.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> dispose() async {
    _debounceWatchTimer?.cancel();
    await _iosEventSub?.cancel();
    await _dirWatchSub?.cancel();
    await _remoteController.close();
  }
}

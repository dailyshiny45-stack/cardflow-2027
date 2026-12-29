import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/utils/web_bridge.dart';
import '../../models/sync_envelope.dart';
import 'local_folder_bridge.dart';
import 'sync_backend.dart';

/// Cross-platform iCloud sync service (native Swift MethodChannel on iOS/iPadOS,
/// local iCloud Drive folder watcher on Windows, disabled gracefully on Web).
class ICloudSyncService implements SyncBackend {
  static const MethodChannel _methodChannel = MethodChannel('com.cardflow.cardflow_2027/icloud');
  static const EventChannel _eventChannel = EventChannel('com.cardflow.cardflow_2027/icloud_events');
  static const String kSyncFileName = 'cardflow_2027_state.json';

  ICloudSyncService({String? windowsFolderPath}) : _customFolderPath = windowsFolderPath ?? '';

  String _customFolderPath;
  final _remoteController = StreamController<SyncEnvelope>.broadcast();
  StreamSubscription<dynamic>? _iosEventSub;
  StreamSubscription<String>? _localWatchSub;
  String? _lastWrittenHash;

  @override
  SyncProviderType get type => SyncProviderType.iCloud;

  void updateCustomFolderPath(String path) {
    _customFolderPath = path;
  }

  String? get resolvedFolderPath {
    if (_customFolderPath.trim().isNotEmpty) return _customFolderPath.trim();
    return detectICloudLocalFolder();
  }

  bool get _useNativeIOS => !kIsWeb && isNativeIOS;

  @override
  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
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
    if (kIsWeb) return null;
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

    final folder = resolvedFolderPath;
    if (folder == null || folder.isEmpty) return null;
    final raw = await readLocalSyncFile(folder, kSyncFileName);
    if (raw == null) return null;
    return _decodeEnvelope(raw);
  }

  @override
  Future<void> push(SyncEnvelope envelope) async {
    if (kIsWeb) {
      throw StateError('웹 브라우저에서는 Google Drive 또는 OneDrive 실시간 동기화를 사용해 주세요.');
    }
    final jsonStr = envelope.toPrettyJson();
    _lastWrittenHash = sha256.convert(utf8.encode(jsonStr)).toString();

    if (_useNativeIOS) {
      await _methodChannel.invokeMethod<void>('writeState', {
        'fileName': kSyncFileName,
        'content': jsonStr,
      });
      return;
    }

    final folder = resolvedFolderPath;
    if (folder == null || folder.isEmpty) {
      throw StateError('iCloud Drive 동기화 폴더를 찾을 수 없습니다. 폴더를 직접 지정해 주세요.');
    }
    await writeLocalSyncFile(folder, kSyncFileName, jsonStr);
  }

  @override
  Stream<SyncEnvelope> watchRemoteChanges() {
    if (!kIsWeb) _startWatching();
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

    if (_localWatchSub != null) return;
    final folder = resolvedFolderPath;
    if (folder == null || folder.isEmpty) return;

    _localWatchSub = watchLocalSyncFile(folder, kSyncFileName).listen(_emitIfRemote);
  }

  void _emitIfRemote(String raw) {
    final hash = sha256.convert(utf8.encode(raw)).toString();
    if (hash == _lastWrittenHash) return;
    final env = _decodeEnvelope(raw);
    if (env != null && !_remoteController.isClosed) {
      _remoteController.add(env);
    }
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
    await _iosEventSub?.cancel();
    await _localWatchSub?.cancel();
    await _remoteController.close();
  }
}

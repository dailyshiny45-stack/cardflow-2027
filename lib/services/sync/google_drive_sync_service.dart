import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../core/utils/web_bridge.dart';
import '../../models/sync_envelope.dart';
import 'local_folder_bridge.dart';
import 'sync_backend.dart';

/// Cross-platform Google Drive real-time sync service (Web PWA, iPhone, iPad, Windows).
///
/// Stores CardFlow 2027 data strictly inside the user's OWN Google Drive private
/// `appDataFolder` (`cardflow_2027_state.json`) — zero external app server storage.
///
/// - On Web PWA: Uses Google OAuth2 browser token flow (`response_type=token`) requiring ONLY
///   a Google OAuth Web Client ID (no client secret).
/// - On Windows Desktop: Also supports watching a local Google Drive Desktop folder.
/// - Real-time sync: Polls file `modifiedTime` / `md5Checksum` every N seconds and pushes
///   local mutations immediately with debounce.
class GoogleDriveSyncService implements SyncBackend {
  static const String kSyncFileName = 'cardflow_2027_state.json';
  static const String kScopes =
      'https://www.googleapis.com/auth/drive.appdata https://www.googleapis.com/auth/userinfo.email';
  static const String kDriveFilesEndpoint = 'https://www.googleapis.com/drive/v3/files';
  static const String kDriveUploadEndpoint = 'https://www.googleapis.com/upload/drive/v3/files';

  static const String _kAccessTokenKey = 'gd_access_token_v1';
  static const String _kExpiresAtKey = 'gd_expires_at_v1';
  static const String _kUserEmailKey = 'gd_user_email_v1';
  static const String _kFileIdKey = 'gd_file_id_v1';

  GoogleDriveSyncService({
    String clientId = '',
    String localFolderPath = '',
    int pollIntervalSeconds = 15,
    http.Client? httpClient,
    FlutterSecureStorage? secureStorage,
    bool enableSecureStorage = true,
  })  : _clientId = clientId,
        _localFolderPath = localFolderPath,
        _pollIntervalSeconds = pollIntervalSeconds.clamp(5, 300),
        _http = httpClient ?? http.Client(),
        _storage = enableSecureStorage ? (secureStorage ?? const FlutterSecureStorage()) : null;

  String _clientId;
  String _localFolderPath;
  int _pollIntervalSeconds;
  final http.Client _http;
  final FlutterSecureStorage? _storage;
  final Map<String, String> _memoryTokens = {};

  final _remoteController = StreamController<SyncEnvelope>.broadcast();
  Timer? _pollTimer;
  StreamSubscription<String>? _localWatchSub;
  String? _cachedFileId;
  String? _lastModifiedOrMd5;
  String? _lastWrittenHash;

  @override
  SyncProviderType get type => SyncProviderType.googleDrive;

  void updateConfig({
    String? clientId,
    String? localFolderPath,
    int? pollIntervalSeconds,
  }) {
    if (clientId != null) _clientId = clientId.trim();
    if (localFolderPath != null) _localFolderPath = localFolderPath.trim();
    if (pollIntervalSeconds != null) _pollIntervalSeconds = pollIntervalSeconds.clamp(5, 300);
  }

  String? get resolvedLocalFolder {
    if (_localFolderPath.isNotEmpty) return _localFolderPath;
    return detectGoogleDriveLocalFolder();
  }

  bool get hasClientId => _clientId.isNotEmpty;

  String get redirectUri {
    if (kIsWeb) return currentWebRedirectUri();
    return 'http://127.0.0.1:48292/callback';
  }

  Future<String?> _readSecret(String key) async {
    if (kIsWeb) {
      final sess = readWebSession(key);
      if (sess != null && sess.isNotEmpty) return sess;
    }
    if (_storage == null) return _memoryTokens[key];
    try {
      return await _storage.read(key: key) ?? _memoryTokens[key];
    } catch (_) {
      return _memoryTokens[key];
    }
  }

  Future<void> _writeSecret(String key, String value) async {
    _memoryTokens[key] = value;
    if (kIsWeb) writeWebSession(key, value);
    if (_storage == null) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<void> _deleteSecret(String key) async {
    _memoryTokens.remove(key);
    if (kIsWeb) removeWebSession(key);
    if (_storage == null) return;
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }

  Future<bool> isSignedIn() async {
    final token = await _getValidAccessToken();
    return token != null && token.isNotEmpty;
  }

  Future<String?> getSignedInUserEmail() => _readSecret(_kUserEmailKey);

  @override
  Future<bool> isAvailable() async {
    if (await isSignedIn()) return true;
    final local = resolvedLocalFolder;
    return local != null && local.isNotEmpty;
  }

  /// Starts Google OAuth2 sign-in.
  /// On Web: redirects browser to Google OAuth2 (`response_type=token`) with zero backend needed.
  Future<String> startOAuthSignIn() async {
    if (!hasClientId) {
      throw StateError('Google Cloud Console에서 발급한 OAuth 2.0 Web Client ID를 먼저 입력해 주세요.');
    }

    final authUri = Uri.https(
      'accounts.google.com',
      '/o/oauth2/v2/auth',
      {
        'client_id': _clientId,
        'redirect_uri': redirectUri,
        'response_type': 'token',
        'scope': kScopes,
        'include_granted_scopes': 'true',
        'prompt': 'consent',
        'state': 'gdrive',
      },
    );

    if (kIsWeb) {
      redirectBrowserTo(authUri.toString());
      return 'WEB_REDIRECTING';
    }

    throw StateError(
      '데스크톱/모바일에서는 웹 앱(PWA)에서 Google 로그인을 사용하거나, Windows Google Drive 로컬 폴더를 지정해 주세요.',
    );
  }

  /// Stores access token received from Web OAuth2 `#access_token=...` redirect callback.
  Future<void> completeWebTokenSignIn({
    required String accessToken,
    int? expiresInSeconds,
  }) async {
    final exp = DateTime.now().toUtc().add(Duration(seconds: (expiresInSeconds ?? 3500) - 60));
    await _writeSecret(_kAccessTokenKey, accessToken);
    await _writeSecret(_kExpiresAtKey, exp.toIso8601String());
    await _fetchUserEmail(accessToken);
  }

  Future<void> signOut() async {
    await _deleteSecret(_kAccessTokenKey);
    await _deleteSecret(_kExpiresAtKey);
    await _deleteSecret(_kUserEmailKey);
    await _deleteSecret(_kFileIdKey);
    _cachedFileId = null;
    _lastModifiedOrMd5 = null;
  }

  Future<String?> _getValidAccessToken() async {
    final token = await _readSecret(_kAccessTokenKey);
    final expRaw = await _readSecret(_kExpiresAtKey);
    final exp = expRaw != null ? DateTime.tryParse(expRaw)?.toUtc() : null;
    if (token != null && token.isNotEmpty && (exp == null || exp.isAfter(DateTime.now().toUtc()))) {
      return token;
    }
    return null;
  }

  Future<void> _fetchUserEmail(String token) async {
    try {
      final resp = await _http.get(
        Uri.parse('https://www.googleapis.com/oauth2/v2/userinfo'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final email = (data['email'] ?? data['name'] ?? '').toString();
        if (email.isNotEmpty) {
          await _writeSecret(_kUserEmailKey, email);
        }
      }
    } catch (_) {}
  }

  Future<_DriveFileMeta?> _findAppDataFile(String token) async {
    final uri = Uri.parse(kDriveFilesEndpoint).replace(queryParameters: {
      'spaces': 'appDataFolder',
      'q': "name='$kSyncFileName' and trashed=false",
      'fields': 'files(id,name,modifiedTime,md5Checksum)',
      'pageSize': '1',
    });
    final resp = await _http.get(uri, headers: {'Authorization': 'Bearer $token'});
    if (resp.statusCode == 401) {
      await signOut();
      throw StateError('Google Drive 인증이 만료되었습니다. 다시 로그인해 주세요.');
    }
    if (resp.statusCode != 200) {
      throw StateError('Google Drive 파일 조회 실패 (${resp.statusCode})');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final files = data['files'];
    if (files is List && files.isNotEmpty && files.first is Map) {
      final f = Map<String, dynamic>.from(files.first as Map);
      final id = f['id']?.toString() ?? '';
      if (id.isNotEmpty) {
        _cachedFileId = id;
        await _writeSecret(_kFileIdKey, id);
        return _DriveFileMeta(
          id: id,
          versionKey: '${f['modifiedTime'] ?? ''}|${f['md5Checksum'] ?? ''}',
        );
      }
    }
    return null;
  }

  @override
  Future<SyncEnvelope?> pull() async {
    final token = await _getValidAccessToken();
    if (token != null) {
      return _pullViaDriveApi(token, onlyIfChanged: false);
    }

    final folder = resolvedLocalFolder;
    if (folder == null || folder.isEmpty) return null;
    final raw = await readLocalSyncFile(folder, kSyncFileName);
    if (raw == null) return null;
    return _decodeEnvelope(raw);
  }

  Future<SyncEnvelope?> _pullViaDriveApi(String token, {required bool onlyIfChanged}) async {
    final meta = await _findAppDataFile(token);
    if (meta == null) return null;
    if (onlyIfChanged && _lastModifiedOrMd5 == meta.versionKey) {
      return null;
    }

    final downloadUri = Uri.parse('$kDriveFilesEndpoint/${meta.id}?alt=media');
    final resp = await _http.get(downloadUri, headers: {'Authorization': 'Bearer $token'});
    if (resp.statusCode != 200) {
      throw StateError('Google Drive 파일 다운로드 실패 (${resp.statusCode})');
    }

    _lastModifiedOrMd5 = meta.versionKey;
    final hash = sha256.convert(resp.bodyBytes).toString();
    if (onlyIfChanged && hash == _lastWrittenHash) return null;

    return _decodeEnvelope(utf8.decode(resp.bodyBytes));
  }

  @override
  Future<void> push(SyncEnvelope envelope) async {
    final jsonStr = envelope.toPrettyJson();
    final bytes = utf8.encode(jsonStr);
    _lastWrittenHash = sha256.convert(bytes).toString();

    final token = await _getValidAccessToken();
    if (token != null) {
      var fileId = _cachedFileId ?? await _readSecret(_kFileIdKey);
      if (fileId == null || fileId.isEmpty) {
        final existing = await _findAppDataFile(token);
        fileId = existing?.id;
      }

      if (fileId != null && fileId.isNotEmpty) {
        final patchUri = Uri.parse('$kDriveUploadEndpoint/$fileId?uploadType=media&fields=id,modifiedTime,md5Checksum');
        final resp = await _http.patch(
          patchUri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: bytes,
        );
        if (resp.statusCode != 200) {
          throw StateError('Google Drive 업데이트 실패 (${resp.statusCode}): ${resp.body}');
        }
        _captureMetaFromResponse(resp.body);
      } else {
        const boundary = 'cardflow_2027_boundary';
        final metadataJson = jsonEncode({
          'name': kSyncFileName,
          'parents': ['appDataFolder'],
          'mimeType': 'application/json',
        });
        final multipartBody = '--$boundary\r\n'
            'Content-Type: application/json; charset=UTF-8\r\n\r\n'
            '$metadataJson\r\n'
            '--$boundary\r\n'
            'Content-Type: application/json; charset=UTF-8\r\n\r\n'
            '$jsonStr\r\n'
            '--$boundary--';

        final createUri = Uri.parse(
          '$kDriveUploadEndpoint?uploadType=multipart&fields=id,modifiedTime,md5Checksum',
        );
        final resp = await _http.post(
          createUri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'multipart/related; boundary=$boundary',
          },
          body: utf8.encode(multipartBody),
        );
        if (resp.statusCode != 200 && resp.statusCode != 201) {
          throw StateError('Google Drive 파일 생성 실패 (${resp.statusCode}): ${resp.body}');
        }
        _captureMetaFromResponse(resp.body);
      }
      return;
    }

    final folder = resolvedLocalFolder;
    if (folder != null && folder.isNotEmpty) {
      await writeLocalSyncFile(folder, kSyncFileName, jsonStr);
      return;
    }

    throw StateError('Google 계정에 로그인하거나 Google Drive 로컬 폴더를 지정해 주세요.');
  }

  void _captureMetaFromResponse(String body) {
    try {
      final data = jsonDecode(body) as Map<String, dynamic>;
      final id = data['id']?.toString();
      if (id != null && id.isNotEmpty) {
        _cachedFileId = id;
        _writeSecret(_kFileIdKey, id);
      }
      _lastModifiedOrMd5 = '${data['modifiedTime'] ?? ''}|${data['md5Checksum'] ?? ''}';
    } catch (_) {}
  }

  @override
  Stream<SyncEnvelope> watchRemoteChanges() {
    _startPolling();
    _startLocalWatch();
    return _remoteController.stream;
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(Duration(seconds: _pollIntervalSeconds), (_) async {
      final token = await _getValidAccessToken();
      if (token == null) return;
      try {
        final remote = await _pullViaDriveApi(token, onlyIfChanged: true);
        if (remote != null && !_remoteController.isClosed) {
          _remoteController.add(remote);
        }
      } catch (_) {}
    });
  }

  void _startLocalWatch() {
    if (_localWatchSub != null) return;
    final folder = resolvedLocalFolder;
    if (folder == null || folder.isEmpty) return;
    _localWatchSub = watchLocalSyncFile(folder, kSyncFileName).listen((raw) {
      final hash = sha256.convert(utf8.encode(raw)).toString();
      if (hash == _lastWrittenHash) return;
      final env = _decodeEnvelope(raw);
      if (env != null && !_remoteController.isClosed) {
        _remoteController.add(env);
      }
    });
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
    _pollTimer?.cancel();
    await _localWatchSub?.cancel();
    await _remoteController.close();
    _http.close();
  }
}

class _DriveFileMeta {
  const _DriveFileMeta({required this.id, required this.versionKey});
  final String id;
  final String versionKey;
}

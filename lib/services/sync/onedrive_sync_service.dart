import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/web_bridge.dart';
import '../../models/sync_envelope.dart';
import 'local_folder_bridge.dart';
import 'sync_backend.dart';

/// Cross-platform Microsoft OneDrive real-time sync service for Web PWA, iPhone, iPad, and Windows.
///
/// Stores data strictly in the user's OWN OneDrive AppFolder (`approot:/cardflow_2027_state.json`):
/// 1) Web PWA: OAuth2 Authorization Code + PKCE (`S256`) browser redirect flow (SPA, zero backend).
/// 2) Windows / iOS / iPadOS: OAuth2 PKCE + desktop loopback / mobile custom URI + Windows folder watcher.
/// 3) Real-time sync: Lightweight `ETag` (`If-None-Match` -> 304) polling + instant debounced push.
class OneDriveSyncService implements SyncBackend {
  static const String kSyncFileName = 'cardflow_2027_state.json';
  static const String kGraphAppRootFileUrl =
      'https://graph.microsoft.com/v1.0/me/drive/special/approot:/$kSyncFileName';
  static const String kGraphAppRootContentUrl =
      'https://graph.microsoft.com/v1.0/me/drive/special/approot:/$kSyncFileName:/content';
  static const String kScopes = 'Files.ReadWrite.AppFolder offline_access User.Read';
  static const int kDesktopLoopbackPort = 48291;
  static const String kDesktopRedirectUri = 'http://127.0.0.1:$kDesktopLoopbackPort/callback';
  static const String kMobileRedirectUri = 'cardflow2027://auth/onedrive';

  static const String _kAccessTokenKey = 'od_access_token_v1';
  static const String _kRefreshTokenKey = 'od_refresh_token_v1';
  static const String _kExpiresAtKey = 'od_expires_at_v1';
  static const String _kUserEmailKey = 'od_user_email_v1';
  static const String _kPendingVerifierKey = 'od_pkce_verifier_v1';

  OneDriveSyncService({
    String clientId = '',
    String tenantId = 'consumers',
    String localFolderPath = '',
    int pollIntervalSeconds = 15,
    http.Client? httpClient,
    FlutterSecureStorage? secureStorage,
    bool enableSecureStorage = true,
  })  : _clientId = clientId,
        _tenantId = tenantId.isEmpty ? 'consumers' : tenantId,
        _localFolderPath = localFolderPath,
        _pollIntervalSeconds = pollIntervalSeconds.clamp(5, 300),
        _http = httpClient ?? http.Client(),
        _storage = enableSecureStorage ? (secureStorage ?? const FlutterSecureStorage()) : null;

  String _clientId;
  String _tenantId;
  String _localFolderPath;
  int _pollIntervalSeconds;
  final http.Client _http;
  final FlutterSecureStorage? _storage;
  final Map<String, String> _memoryTokens = {};

  final _remoteController = StreamController<SyncEnvelope>.broadcast();
  Timer? _pollTimer;
  StreamSubscription<String>? _localWatchSub;
  String? _lastETag;
  String? _lastWrittenHash;
  String? _pendingCodeVerifier;

  @override
  SyncProviderType get type => SyncProviderType.oneDrive;

  void updateConfig({
    String? clientId,
    String? tenantId,
    String? localFolderPath,
    int? pollIntervalSeconds,
  }) {
    if (clientId != null) _clientId = clientId.trim();
    if (tenantId != null && tenantId.trim().isNotEmpty) _tenantId = tenantId.trim();
    if (localFolderPath != null) _localFolderPath = localFolderPath.trim();
    if (pollIntervalSeconds != null) _pollIntervalSeconds = pollIntervalSeconds.clamp(5, 300);
  }

  String? get resolvedLocalFolder {
    if (_localFolderPath.isNotEmpty) return _localFolderPath;
    return detectOneDriveLocalFolder();
  }

  bool get hasClientId => _clientId.isNotEmpty;

  String get redirectUri {
    if (kIsWeb) return currentWebRedirectUri();
    if (isNativeDesktop) return kDesktopRedirectUri;
    return kMobileRedirectUri;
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
    final token = await _readSecret(_kRefreshTokenKey) ?? await _readSecret(_kAccessTokenKey);
    return token != null && token.isNotEmpty;
  }

  Future<String?> getSignedInUserEmail() => _readSecret(_kUserEmailKey);

  @override
  Future<bool> isAvailable() async {
    if (hasClientId && await isSignedIn()) return true;
    final local = resolvedLocalFolder;
    return local != null && local.isNotEmpty;
  }

  /// Generates PKCE verifier/challenge and starts Microsoft login across Web, Windows, and iOS/iPadOS.
  Future<String> startOAuthSignIn() async {
    if (!hasClientId) {
      throw StateError('Microsoft Entra ID(Azure) Client ID를 먼저 입력해 주세요.');
    }

    final verifier = _generateCodeVerifier();
    _pendingCodeVerifier = verifier;
    writeWebSession(_kPendingVerifierKey, verifier);

    final challenge = base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');

    final authUri = Uri.https(
      'login.microsoftonline.com',
      '/$_tenantId/oauth2/v2.0/authorize',
      {
        'client_id': _clientId,
        'response_type': 'code',
        'redirect_uri': redirectUri,
        'response_mode': 'query',
        'scope': kScopes,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': 'onedrive',
      },
    );

    if (kIsWeb) {
      redirectBrowserTo(authUri.toString());
      return 'WEB_REDIRECTING';
    }

    if (isNativeDesktop) {
      final code = await waitForDesktopLoopbackCode(
        port: kDesktopLoopbackPort,
        providerDisplayName: 'OneDrive',
        launchBrowser: () async {
          await launchUrl(authUri, mode: LaunchMode.externalApplication);
        },
      );
      await completeOAuthWithCode(code);
      return (await getSignedInUserEmail()) ?? 'Microsoft 계정';
    }

    await launchUrl(authUri, mode: LaunchMode.externalApplication);
    return 'BROWSER_LAUNCHED';
  }

  /// Completes OAuth2 PKCE token exchange with the authorization code (Web, Desktop, or Mobile).
  Future<void> completeOAuthWithCode(String codeOrUrl) async {
    var code = codeOrUrl.trim();
    if (code.contains('code=')) {
      final parsed = Uri.tryParse(code);
      code = parsed?.queryParameters['code'] ?? code;
    }
    final verifier = _pendingCodeVerifier ?? readWebSession(_kPendingVerifierKey);
    if (verifier == null || verifier.isEmpty) {
      throw StateError('먼저 OneDrive 로그인을 시작해 주세요.');
    }

    final tokenUri = Uri.https('login.microsoftonline.com', '/$_tenantId/oauth2/v2.0/token');
    final resp = await _http.post(
      tokenUri,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': _clientId,
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirectUri,
        'code_verifier': verifier,
        'scope': kScopes,
      },
    );

    if (resp.statusCode != 200) {
      throw StateError('OneDrive 토큰 발급 실패 (${resp.statusCode}): ${resp.body}');
    }
    removeWebSession(_kPendingVerifierKey);
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    await _storeTokens(data);
    await _fetchUserProfile();
  }

  Future<void> signOut() async {
    await _deleteSecret(_kAccessTokenKey);
    await _deleteSecret(_kRefreshTokenKey);
    await _deleteSecret(_kExpiresAtKey);
    await _deleteSecret(_kUserEmailKey);
    removeWebSession(_kPendingVerifierKey);
    _lastETag = null;
  }

  Future<void> _storeTokens(Map<String, dynamic> data) async {
    final access = data['access_token']?.toString();
    final refresh = data['refresh_token']?.toString();
    final expiresIn = (data['expires_in'] is num) ? (data['expires_in'] as num).round() : 3600;
    if (access != null) await _writeSecret(_kAccessTokenKey, access);
    if (refresh != null) await _writeSecret(_kRefreshTokenKey, refresh);
    final exp = DateTime.now().toUtc().add(Duration(seconds: expiresIn - 60));
    await _writeSecret(_kExpiresAtKey, exp.toIso8601String());
  }

  Future<String?> _getValidAccessToken() async {
    final access = await _readSecret(_kAccessTokenKey);
    final expRaw = await _readSecret(_kExpiresAtKey);
    final exp = expRaw != null ? DateTime.tryParse(expRaw)?.toUtc() : null;
    if (access != null && access.isNotEmpty && exp != null && exp.isAfter(DateTime.now().toUtc())) {
      return access;
    }

    final refresh = await _readSecret(_kRefreshTokenKey);
    if (refresh == null || refresh.isEmpty || !hasClientId) return null;

    final tokenUri = Uri.https('login.microsoftonline.com', '/$_tenantId/oauth2/v2.0/token');
    final resp = await _http.post(
      tokenUri,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': _clientId,
        'grant_type': 'refresh_token',
        'refresh_token': refresh,
        'scope': kScopes,
      },
    );
    if (resp.statusCode != 200) return null;
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    await _storeTokens(data);
    return data['access_token']?.toString();
  }

  Future<void> _fetchUserProfile() async {
    final token = await _getValidAccessToken();
    if (token == null) return;
    try {
      final resp = await _http.get(
        Uri.parse('https://graph.microsoft.com/v1.0/me'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final email =
            (data['userPrincipalName'] ?? data['mail'] ?? data['displayName'] ?? '').toString();
        if (email.isNotEmpty) {
          await _writeSecret(_kUserEmailKey, email);
        }
      }
    } catch (_) {}
  }

  @override
  Future<SyncEnvelope?> pull() async {
    final token = await _getValidAccessToken();
    if (token != null) {
      return _pullViaGraph(token);
    }

    final folder = resolvedLocalFolder;
    if (folder == null || folder.isEmpty) return null;
    final raw = await readLocalSyncFile(folder, kSyncFileName);
    if (raw == null) return null;
    return _decodeEnvelope(raw);
  }

  Future<SyncEnvelope?> _pullViaGraph(String token, {bool useETag = false}) async {
    final metaHeaders = <String, String>{
      'Authorization': 'Bearer $token',
      if (useETag && _lastETag != null) 'If-None-Match': _lastETag!,
    };
    final metaResp = await _http.get(Uri.parse(kGraphAppRootFileUrl), headers: metaHeaders);
    if (metaResp.statusCode == 304 || metaResp.statusCode == 404) {
      return null;
    }
    if (metaResp.statusCode != 200) {
      throw StateError('OneDrive 메타데이터 조회 실패 (${metaResp.statusCode})');
    }

    final meta = jsonDecode(metaResp.body) as Map<String, dynamic>;
    final newETag = meta['eTag']?.toString() ?? meta['cTag']?.toString();
    if (useETag && newETag != null && newETag == _lastETag) {
      return null;
    }

    final contentResp = await _http.get(
      Uri.parse(kGraphAppRootContentUrl),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (contentResp.statusCode != 200) {
      throw StateError('OneDrive 파일 다운로드 실패 (${contentResp.statusCode})');
    }

    _lastETag = newETag;
    final hash = sha256.convert(contentResp.bodyBytes).toString();
    if (useETag && hash == _lastWrittenHash) return null;
    return _decodeEnvelope(utf8.decode(contentResp.bodyBytes));
  }

  @override
  Future<void> push(SyncEnvelope envelope) async {
    final jsonStr = envelope.toPrettyJson();
    final bytes = utf8.encode(jsonStr);
    _lastWrittenHash = sha256.convert(bytes).toString();

    final token = await _getValidAccessToken();
    if (token != null) {
      final resp = await _http.put(
        Uri.parse(kGraphAppRootContentUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: bytes,
      );
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        throw StateError('OneDrive 업로드 실패 (${resp.statusCode}): ${resp.body}');
      }
      try {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        _lastETag = data['eTag']?.toString() ?? data['cTag']?.toString();
      } catch (_) {}
    }

    final folder = resolvedLocalFolder;
    if (folder != null && folder.isNotEmpty) {
      await writeLocalSyncFile(folder, kSyncFileName, jsonStr);
    } else if (token == null) {
      throw StateError('OneDrive 계정에 로그인하거나 로컬 OneDrive 폴더를 지정해 주세요.');
    }
  }

  @override
  Stream<SyncEnvelope> watchRemoteChanges() {
    _startGraphPolling();
    _startLocalFolderWatch();
    return _remoteController.stream;
  }

  void _startGraphPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(Duration(seconds: _pollIntervalSeconds), (_) async {
      final token = await _getValidAccessToken();
      if (token == null) return;
      try {
        final remote = await _pullViaGraph(token, useETag: true);
        if (remote != null && !_remoteController.isClosed) {
          _remoteController.add(remote);
        }
      } catch (_) {}
    });
  }

  void _startLocalFolderWatch() {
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

  static String _generateCodeVerifier() {
    final rand = Random.secure();
    final bytes = List<int>.generate(48, (_) => rand.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  @override
  Future<void> dispose() async {
    _pollTimer?.cancel();
    await _localWatchSub?.cancel();
    await _remoteController.close();
    _http.close();
  }
}

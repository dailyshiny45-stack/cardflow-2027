import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../models/sync_envelope.dart';
import 'sync_backend.dart';

/// Cross-platform Microsoft OneDrive real-time sync service for iPhone, iPad, and Windows.
///
/// Supports two modes seamlessly:
/// 1) Microsoft Graph API (OAuth2 PKCE + AppFolder + ETag real-time polling + instant push)
///    -> Works identically across iPhone, iPad, and Windows with personal Microsoft accounts.
/// 2) Windows local OneDrive sync folder watcher (`Directory.watch()`)
///    -> Zero-configuration instant sync on Windows PCs without Azure Client ID.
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

  OneDriveSyncService({
    String clientId = '',
    String tenantId = 'consumers',
    String localFolderPath = '',
    int pollIntervalSeconds = 20,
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
  StreamSubscription<FileSystemEvent>? _dirWatchSub;
  Timer? _watchDebounce;
  String? _lastETag;
  String? _lastWrittenHash;
  String? _pendingCodeVerifier;
  HttpServer? _loopbackServer;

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

  /// Auto-detects the default OneDrive folder on Windows.
  static String? detectWindowsOneDriveFolder() {
    if (kIsWeb) return null;
    try {
      if (Platform.isWindows) {
        final env = Platform.environment;
        final base = env['OneDriveConsumer'] ?? env['OneDrive'] ?? env['OneDriveCommercial'];
        if (base != null && base.isNotEmpty && Directory(base).existsSync()) {
          return p.join(base, 'CardFlow2027');
        }
      }
    } catch (_) {}
    return null;
  }

  String? get resolvedLocalFolder {
    if (_localFolderPath.isNotEmpty) return _localFolderPath;
    return detectWindowsOneDriveFolder();
  }

  bool get hasClientId => _clientId.isNotEmpty;

  String get redirectUri {
    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      return kDesktopRedirectUri;
    }
    return kMobileRedirectUri;
  }

  Future<String?> _readSecret(String key) async {
    if (_storage == null) return _memoryTokens[key];
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return _memoryTokens[key];
    }
  }

  Future<void> _writeSecret(String key, String value) async {
    _memoryTokens[key] = value;
    if (_storage == null) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<void> _deleteSecret(String key) async {
    _memoryTokens.remove(key);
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

  /// Generates PKCE verifier/challenge and opens Microsoft login in system browser.
  /// On Windows/Desktop, automatically captures the callback via loopback HTTP server.
  Future<String> startOAuthSignIn() async {
    if (!hasClientId) {
      throw StateError('Microsoft Entra ID(Azure) Client ID를 먼저 입력해 주세요.');
    }

    final verifier = _generateCodeVerifier();
    _pendingCodeVerifier = verifier;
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
      },
    );

    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      await _loopbackServer?.close(force: true);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, kDesktopLoopbackPort);
      _loopbackServer = server;

      final codeCompleter = Completer<String>();
      server.listen((req) async {
        final code = req.uri.queryParameters['code'];
        final err = req.uri.queryParameters['error_description'] ?? req.uri.queryParameters['error'];
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.html
          ..write(
            '<html><body style="font-family:sans-serif;text-align:center;padding:48px;">'
            '<h2>CardFlow 2027 OneDrive 연결 완료</h2>'
            '<p>이 브라우저 창을 닫고 앱으로 돌아가 주세요.</p>'
            '</body></html>',
          );
        await req.response.close();
        await server.close(force: true);
        _loopbackServer = null;
        if (!codeCompleter.isCompleted) {
          if (code != null && code.isNotEmpty) {
            codeCompleter.complete(code);
          } else {
            codeCompleter.completeError(StateError(err ?? 'OneDrive 인증이 취소되었습니다.'));
          }
        }
      });

      await launchUrl(authUri, mode: LaunchMode.externalApplication);
      final code = await codeCompleter.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () async {
          await _loopbackServer?.close(force: true);
          _loopbackServer = null;
          throw TimeoutException('OneDrive 로그인 대기 시간이 초과되었습니다.');
        },
      );
      await completeOAuthWithCode(code);
      return (await getSignedInUserEmail()) ?? 'Microsoft 계정';
    }

    // Mobile (iPhone/iPad): open system browser; app receives callback URL or user pastes code
    await launchUrl(authUri, mode: LaunchMode.externalApplication);
    return 'BROWSER_LAUNCHED';
  }

  /// Completes OAuth2 PKCE token exchange with the authorization code (mobile or desktop).
  Future<void> completeOAuthWithCode(String codeOrUrl) async {
    var code = codeOrUrl.trim();
    if (code.contains('code=')) {
      final parsed = Uri.tryParse(code);
      code = parsed?.queryParameters['code'] ?? code;
    }
    final verifier = _pendingCodeVerifier;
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
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    await _storeTokens(data);
    await _fetchUserProfile();
  }

  Future<void> signOut() async {
    await _deleteSecret(_kAccessTokenKey);
    await _deleteSecret(_kRefreshTokenKey);
    await _deleteSecret(_kExpiresAtKey);
    await _deleteSecret(_kUserEmailKey);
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
        final email = (data['userPrincipalName'] ?? data['mail'] ?? data['displayName'] ?? '')
            .toString();
        if (email.isNotEmpty) {
          await _writeSecret(_kUserEmailKey, email);
        }
      }
    } catch (_) {}
  }

  @override
  Future<SyncEnvelope?> pull() async {
    // 1) Prefer Microsoft Graph API when signed in (works across iPhone, iPad, Windows)
    final token = await _getValidAccessToken();
    if (token != null) {
      return _pullViaGraph(token);
    }

    // 2) Fallback: Windows local OneDrive folder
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
    final bodyText = utf8.decode(contentResp.bodyBytes);
    final hash = sha256.convert(contentResp.bodyBytes).toString();
    if (useETag && hash == _lastWrittenHash) return null;
    return _decodeEnvelope(bodyText);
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

    // Also write to Windows local OneDrive folder if configured/available
    final file = _resolveLocalFile();
    if (file != null) {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonStr, flush: true);
      await tmp.rename(file.path);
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
      } catch (_) {
        // Silent retry on next poll tick (offline-first)
      }
    });
  }

  void _startLocalFolderWatch() {
    if (_dirWatchSub != null) return;
    final folder = resolvedLocalFolder;
    if (folder == null || folder.isEmpty) return;

    final dir = Directory(folder);
    try {
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _dirWatchSub = dir.watch(events: FileSystemEvent.all).listen(
        (event) {
          final matchesTarget = event.path.endsWith(kSyncFileName) ||
              (event is FileSystemMoveEvent && (event.destination?.endsWith(kSyncFileName) ?? false));
          if (!matchesTarget) return;
          _watchDebounce?.cancel();
          _watchDebounce = Timer(const Duration(milliseconds: 300), () async {
            final file = File(p.join(folder, kSyncFileName));
            if (!await file.exists()) return;
            try {
              final raw = await file.readAsString();
              final hash = sha256.convert(utf8.encode(raw)).toString();
              if (hash == _lastWrittenHash) return;
              final env = _decodeEnvelope(raw);
              if (env != null && !_remoteController.isClosed) {
                _remoteController.add(env);
              }
            } catch (_) {}
          });
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  File? _resolveLocalFile() {
    final folder = resolvedLocalFolder;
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

  static String _generateCodeVerifier() {
    final rand = Random.secure();
    final bytes = List<int>.generate(48, (_) => rand.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  @override
  Future<void> dispose() async {
    _pollTimer?.cancel();
    _watchDebounce?.cancel();
    await _dirWatchSub?.cancel();
    await _loopbackServer?.close(force: true);
    await _remoteController.close();
    _http.close();
  }
}

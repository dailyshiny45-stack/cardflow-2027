import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/web_bridge.dart';
import '../models/sync_envelope.dart';
import '../services/local_storage_service.dart';
import '../services/sync/google_drive_sync_service.dart';
import '../services/sync/icloud_sync_service.dart';
import '../services/sync/onedrive_sync_service.dart';
import '../services/sync/sync_backend.dart';
import 'app_state_provider.dart';

class SyncHubState {
  const SyncHubState({
    required this.settings,
    required this.googleDrive,
    required this.oneDrive,
    required this.iCloud,
    this.recentLogs = const [],
  });

  final SyncSettings settings;
  final ProviderSyncStatus googleDrive;
  final ProviderSyncStatus oneDrive;
  final ProviderSyncStatus iCloud;
  final List<String> recentLogs;

  bool get hasAnyCloudConnected =>
      (settings.googleDriveEnabled && googleDrive.isSignedIn) ||
      (settings.oneDriveEnabled && oneDrive.isSignedIn) ||
      (settings.iCloudEnabled && iCloud.isSignedIn);

  SyncHubState copyWith({
    SyncSettings? settings,
    ProviderSyncStatus? googleDrive,
    ProviderSyncStatus? oneDrive,
    ProviderSyncStatus? iCloud,
    List<String>? recentLogs,
  }) {
    return SyncHubState(
      settings: settings ?? this.settings,
      googleDrive: googleDrive ?? this.googleDrive,
      oneDrive: oneDrive ?? this.oneDrive,
      iCloud: iCloud ?? this.iCloud,
      recentLogs: recentLogs ?? this.recentLogs,
    );
  }
}

class SyncHubNotifier extends StateNotifier<SyncHubState> {
  SyncHubNotifier({
    required LocalStorageService storage,
    required CardFlowNotifier appNotifier,
    GoogleDriveSyncService? googleDriveService,
    OneDriveSyncService? oneDriveService,
    ICloudSyncService? iCloudService,
  })  : _storage = storage,
        _appNotifier = appNotifier,
        _googleDrive = googleDriveService ?? GoogleDriveSyncService(),
        _oneDrive = oneDriveService ?? OneDriveSyncService(),
        _iCloud = iCloudService ?? ICloudSyncService(),
        super(
          SyncHubState(
            settings: storage.loadSyncSettings(),
            googleDrive: const ProviderSyncStatus(type: SyncProviderType.googleDrive),
            oneDrive: const ProviderSyncStatus(type: SyncProviderType.oneDrive),
            iCloud: const ProviderSyncStatus(type: SyncProviderType.iCloud),
          ),
        ) {
    _init();
  }

  final LocalStorageService _storage;
  final CardFlowNotifier _appNotifier;
  final GoogleDriveSyncService _googleDrive;
  final OneDriveSyncService _oneDrive;
  final ICloudSyncService _iCloud;

  Timer? _pushDebounce;
  StreamSubscription<SyncEnvelope>? _googleDriveSub;
  StreamSubscription<SyncEnvelope>? _oneDriveSub;
  StreamSubscription<SyncEnvelope>? _iCloudSub;

  String get currentWebCallbackUri => kIsWeb ? currentWebRedirectUri() : '';

  Future<void> _init() async {
    final s = state.settings;
    _googleDrive.updateConfig(
      clientId: s.googleDriveClientId,
      localFolderPath: s.googleDriveLocalFolderPath,
      pollIntervalSeconds: s.pollIntervalSeconds,
    );
    _oneDrive.updateConfig(
      clientId: s.oneDriveClientId,
      tenantId: s.oneDriveTenantId,
      localFolderPath: s.oneDriveLocalFolderPath,
      pollIntervalSeconds: s.pollIntervalSeconds,
    );
    _iCloud.updateCustomFolderPath(s.iCloudWindowsFolderPath);

    _appNotifier.onLocalMutation = (envelope) {
      if (!state.settings.autoSyncOnEdit) return;
      _pushDebounce?.cancel();
      _pushDebounce = Timer(const Duration(milliseconds: 1200), () {
        pushEnabledBackends(envelope);
      });
    };

    // Intercept Web OAuth2 redirects (?code=...&state=onedrive or #access_token=...&state=gdrive)
    if (kIsWeb) {
      final cb = consumeWebOAuthCallback();
      if (cb != null) {
        await _handleWebOAuthCallback(cb);
      }
    }

    await _refreshStatuses();
    if (state.settings.googleDriveEnabled) {
      _attachGoogleDriveWatcher();
      if (await _googleDrive.isAvailable()) await syncNowGoogleDrive();
    }
    if (state.settings.oneDriveEnabled) {
      _attachOneDriveWatcher();
      if (await _oneDrive.isAvailable()) await syncNowOneDrive();
    }
    if (state.settings.iCloudEnabled) {
      _attachICloudWatcher();
    }
  }

  Future<void> _handleWebOAuthCallback(WebOAuthCallback cb) async {
    if (cb.error != null && cb.error!.isNotEmpty) {
      _addLog('${cb.provider} OAuth 로그인 오류: ${cb.error}');
      return;
    }
    try {
      if (cb.provider == 'gdrive' && cb.accessToken != null && cb.accessToken!.isNotEmpty) {
        await _googleDrive.completeWebTokenSignIn(
          accessToken: cb.accessToken!,
          expiresInSeconds: cb.expiresIn,
        );
        await updateSettings(state.settings.copyWith(googleDriveEnabled: true));
        await syncNowGoogleDrive();
        _addLog('Google Drive 웹 로그인 및 실시간 동기화 연결 완료');
      } else if (cb.provider == 'onedrive' && cb.code != null && cb.code!.isNotEmpty) {
        await _oneDrive.completeOAuthWithCode(cb.code!);
        await updateSettings(state.settings.copyWith(oneDriveEnabled: true));
        await syncNowOneDrive();
        _addLog('OneDrive 웹 로그인 및 실시간 동기화 연결 완료');
      }
    } catch (e) {
      _addLog('${cb.provider} OAuth 완료 실패: $e');
    }
  }

  void _addLog(String message) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final next = ['[$ts] $message', ...state.recentLogs].take(15).toList();
    state = state.copyWith(recentLogs: next);
  }

  Future<void> _refreshStatuses() async {
    final s = state.settings;
    final gdSignedIn = await _googleDrive.isSignedIn();
    final gdEmail = await _googleDrive.getSignedInUserEmail();
    final gdAvail = await _googleDrive.isAvailable();

    final odSignedIn = await _oneDrive.isSignedIn();
    final odEmail = await _oneDrive.getSignedInUserEmail();
    final odAvail = await _oneDrive.isAvailable();

    final icAvail = await _iCloud.isAvailable();

    state = state.copyWith(
      googleDrive: state.googleDrive.copyWith(
        state: !s.googleDriveEnabled
            ? SyncConnectionState.disabled
            : (gdAvail ? SyncConnectionState.ready : SyncConnectionState.needsSetup),
        message: !s.googleDriveEnabled
            ? '비활성화됨'
            : (gdSignedIn
                ? 'Google Drive 실시간 동기화 중 (${s.pollIntervalSeconds}초 간격)'
                : (gdAvail
                    ? 'Windows Google Drive 폴더 감시 중'
                    : 'Google Client ID 입력 후 로그인해 주세요')),
        accountOrPath: gdEmail ?? _googleDrive.resolvedLocalFolder,
        isSignedIn: gdSignedIn || gdAvail,
      ),
      oneDrive: state.oneDrive.copyWith(
        state: !s.oneDriveEnabled
            ? SyncConnectionState.disabled
            : (odAvail ? SyncConnectionState.ready : SyncConnectionState.needsSetup),
        message: !s.oneDriveEnabled
            ? '비활성화됨'
            : (odSignedIn
                ? 'OneDrive 실시간 동기화 중 (${s.pollIntervalSeconds}초 간격)'
                : (odAvail
                    ? 'Windows OneDrive 로컬 폴더 감시 중'
                    : 'Microsoft Client ID 입력 후 로그인해 주세요')),
        accountOrPath: odEmail ?? _oneDrive.resolvedLocalFolder,
        isSignedIn: odSignedIn || odAvail,
      ),
      iCloud: state.iCloud.copyWith(
        state: kIsWeb
            ? SyncConnectionState.disabled
            : (!s.iCloudEnabled
                ? SyncConnectionState.disabled
                : (icAvail ? SyncConnectionState.ready : SyncConnectionState.needsSetup)),
        message: kIsWeb
            ? '웹 브라우저에서는 Google Drive / OneDrive를 사용해 주세요'
            : (!s.iCloudEnabled
                ? '비활성화됨'
                : (icAvail ? 'iCloud 실시간 감시 활성화됨' : 'iCloud 컨테이너 또는 폴더를 지정해 주세요')),
        accountOrPath: kIsWeb ? null : (_iCloud.resolvedFolderPath ?? 'iCloud Drive 앱 컨테이너'),
        isSignedIn: icAvail,
      ),
    );
  }

  Future<void> updateSettings(SyncSettings next) async {
    await _storage.saveSyncSettings(next);
    state = state.copyWith(settings: next);

    _googleDrive.updateConfig(
      clientId: next.googleDriveClientId,
      localFolderPath: next.googleDriveLocalFolderPath,
      pollIntervalSeconds: next.pollIntervalSeconds,
    );
    _oneDrive.updateConfig(
      clientId: next.oneDriveClientId,
      tenantId: next.oneDriveTenantId,
      localFolderPath: next.oneDriveLocalFolderPath,
      pollIntervalSeconds: next.pollIntervalSeconds,
    );
    _iCloud.updateCustomFolderPath(next.iCloudWindowsFolderPath);

    if (next.googleDriveEnabled) {
      _attachGoogleDriveWatcher();
    } else {
      await _googleDriveSub?.cancel();
      _googleDriveSub = null;
    }

    if (next.oneDriveEnabled) {
      _attachOneDriveWatcher();
    } else {
      await _oneDriveSub?.cancel();
      _oneDriveSub = null;
    }

    if (next.iCloudEnabled && !kIsWeb) {
      _attachICloudWatcher();
    } else {
      await _iCloudSub?.cancel();
      _iCloudSub = null;
    }

    if (next.cloudOnlyStorage) {
      _addLog('클라우드 전용 모드 활성화 — 기기/브라우저 로컬 금융 데이터 삭제됨');
    }

    await _refreshStatuses();
  }

  void _attachGoogleDriveWatcher() {
    _googleDriveSub?.cancel();
    _googleDriveSub = _googleDrive.watchRemoteChanges().listen((remote) async {
      await _appNotifier.mergeRemoteEnvelope(remote);
      state = state.copyWith(
        googleDrive: state.googleDrive.copyWith(
          state: SyncConnectionState.synced,
          message: 'Google Drive 변경사항 실시간 반영됨',
          lastSyncedAt: DateTime.now(),
        ),
      );
      _addLog('Google Drive에서 다른 기기(${remote.deviceName}) 변경사항을 병합했습니다.');
    });
  }

  void _attachOneDriveWatcher() {
    _oneDriveSub?.cancel();
    _oneDriveSub = _oneDrive.watchRemoteChanges().listen((remote) async {
      await _appNotifier.mergeRemoteEnvelope(remote);
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.synced,
          message: 'OneDrive 변경사항 실시간 반영됨',
          lastSyncedAt: DateTime.now(),
        ),
      );
      _addLog('OneDrive에서 다른 기기(${remote.deviceName}) 변경사항을 병합했습니다.');
    });
  }

  void _attachICloudWatcher() {
    _iCloudSub?.cancel();
    _iCloudSub = _iCloud.watchRemoteChanges().listen((remote) async {
      await _appNotifier.mergeRemoteEnvelope(remote);
      state = state.copyWith(
        iCloud: state.iCloud.copyWith(
          state: SyncConnectionState.synced,
          message: 'iCloud 변경사항 실시간 반영됨',
          lastSyncedAt: DateTime.now(),
        ),
      );
      _addLog('iCloud에서 다른 기기(${remote.deviceName}) 변경사항을 병합했습니다.');
    });
  }

  // ===== Google Drive Actions =====

  Future<String> signInGoogleDrive() async {
    try {
      state = state.copyWith(
        googleDrive: state.googleDrive.copyWith(
          state: SyncConnectionState.syncing,
          message: 'Google 계정 로그인 중...',
        ),
      );
      return await _googleDrive.startOAuthSignIn();
    } catch (e) {
      state = state.copyWith(
        googleDrive: state.googleDrive.copyWith(
          state: SyncConnectionState.error,
          message: e.toString(),
        ),
      );
      _addLog('Google Drive 로그인 오류: $e');
      rethrow;
    }
  }

  Future<void> signOutGoogleDrive() async {
    await _googleDrive.signOut();
    await _refreshStatuses();
    _addLog('Google Drive 계정 로그아웃 완료');
  }

  Future<void> syncNowGoogleDrive() async {
    state = state.copyWith(
      googleDrive: state.googleDrive.copyWith(
        state: SyncConnectionState.syncing,
        message: 'Google Drive 동기화 중...',
      ),
    );
    try {
      final remote = await _googleDrive.pull();
      SyncEnvelope toPush = _appNotifier.state.envelope;
      if (remote != null) {
        toPush = await _appNotifier.mergeRemoteEnvelope(remote);
      }
      await _googleDrive.push(toPush);
      state = state.copyWith(
        googleDrive: state.googleDrive.copyWith(
          state: SyncConnectionState.synced,
          message: 'Google Drive 동기화 완료',
          lastSyncedAt: DateTime.now(),
          isSignedIn: true,
          accountOrPath:
              await _googleDrive.getSignedInUserEmail() ?? _googleDrive.resolvedLocalFolder,
        ),
      );
      _addLog('Google Drive 양방향 동기화 완료 (rev ${toPush.revision})');
    } catch (e) {
      state = state.copyWith(
        googleDrive: state.googleDrive.copyWith(
          state: SyncConnectionState.error,
          message: e.toString(),
        ),
      );
      _addLog('Google Drive 동기화 실패: $e');
    }
  }

  // ===== OneDrive Actions =====

  Future<String> signInOneDrive() async {
    try {
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.syncing,
          message: 'Microsoft 계정 로그인 중...',
        ),
      );
      final res = await _oneDrive.startOAuthSignIn();
      if (res != 'BROWSER_LAUNCHED' && res != 'WEB_REDIRECTING') {
        await updateSettings(state.settings.copyWith(oneDriveEnabled: true));
        await syncNowOneDrive();
        _addLog('OneDrive($res) 로그인 및 동기화 연결 완료');
      }
      return res;
    } catch (e) {
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.error,
          message: e.toString(),
        ),
      );
      _addLog('OneDrive 로그인 오류: $e');
      rethrow;
    }
  }

  Future<void> completeMobileOneDriveCode(String codeOrUrl) async {
    await _oneDrive.completeOAuthWithCode(codeOrUrl);
    await updateSettings(state.settings.copyWith(oneDriveEnabled: true));
    await syncNowOneDrive();
    _addLog('OneDrive OAuth 코드 연결 완료');
  }

  Future<void> signOutOneDrive() async {
    await _oneDrive.signOut();
    await _refreshStatuses();
    _addLog('OneDrive 계정 로그아웃 완료');
  }

  Future<void> syncNowOneDrive() async {
    state = state.copyWith(
      oneDrive: state.oneDrive.copyWith(
        state: SyncConnectionState.syncing,
        message: 'OneDrive 동기화 중...',
      ),
    );
    try {
      final remote = await _oneDrive.pull();
      SyncEnvelope toPush = _appNotifier.state.envelope;
      if (remote != null) {
        toPush = await _appNotifier.mergeRemoteEnvelope(remote);
      }
      await _oneDrive.push(toPush);
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.synced,
          message: 'OneDrive 동기화 완료',
          lastSyncedAt: DateTime.now(),
          isSignedIn: true,
          accountOrPath: await _oneDrive.getSignedInUserEmail() ?? _oneDrive.resolvedLocalFolder,
        ),
      );
      _addLog('OneDrive 양방향 동기화 완료 (rev ${toPush.revision})');
    } catch (e) {
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.error,
          message: e.toString(),
        ),
      );
      _addLog('OneDrive 동기화 실패: $e');
    }
  }

  // ===== iCloud Actions =====

  Future<void> syncNowICloud() async {
    state = state.copyWith(
      iCloud: state.iCloud.copyWith(
        state: SyncConnectionState.syncing,
        message: 'iCloud 동기화 중...',
      ),
    );
    try {
      final remote = await _iCloud.pull();
      SyncEnvelope toPush = _appNotifier.state.envelope;
      if (remote != null) {
        toPush = await _appNotifier.mergeRemoteEnvelope(remote);
      }
      await _iCloud.push(toPush);
      state = state.copyWith(
        iCloud: state.iCloud.copyWith(
          state: SyncConnectionState.synced,
          message: 'iCloud 동기화 완료',
          lastSyncedAt: DateTime.now(),
          isSignedIn: true,
        ),
      );
      _addLog('iCloud 양방향 동기화 완료 (rev ${toPush.revision})');
    } catch (e) {
      state = state.copyWith(
        iCloud: state.iCloud.copyWith(
          state: SyncConnectionState.error,
          message: e.toString(),
        ),
      );
      _addLog('iCloud 동기화 실패: $e');
    }
  }

  // ===== Push & Sync All =====

  Future<void> pushEnabledBackends(SyncEnvelope envelope) async {
    if (state.settings.googleDriveEnabled) {
      try {
        await _googleDrive.push(envelope);
        state = state.copyWith(
          googleDrive: state.googleDrive.copyWith(
            state: SyncConnectionState.synced,
            message: 'Google Drive 자동 저장됨',
            lastSyncedAt: DateTime.now(),
          ),
        );
      } catch (e) {
        state = state.copyWith(
          googleDrive: state.googleDrive.copyWith(
            state: SyncConnectionState.error,
            message: '자동 저장 오류: $e',
          ),
        );
      }
    }

    if (state.settings.oneDriveEnabled) {
      try {
        await _oneDrive.push(envelope);
        state = state.copyWith(
          oneDrive: state.oneDrive.copyWith(
            state: SyncConnectionState.synced,
            message: 'OneDrive 자동 저장됨',
            lastSyncedAt: DateTime.now(),
          ),
        );
      } catch (e) {
        state = state.copyWith(
          oneDrive: state.oneDrive.copyWith(
            state: SyncConnectionState.error,
            message: '자동 저장 오류: $e',
          ),
        );
      }
    }

    if (state.settings.iCloudEnabled && !kIsWeb) {
      try {
        await _iCloud.push(envelope);
        state = state.copyWith(
          iCloud: state.iCloud.copyWith(
            state: SyncConnectionState.synced,
            message: 'iCloud 자동 저장됨',
            lastSyncedAt: DateTime.now(),
          ),
        );
      } catch (e) {
        state = state.copyWith(
          iCloud: state.iCloud.copyWith(
            state: SyncConnectionState.error,
            message: '자동 저장 오류: $e',
          ),
        );
      }
    }
  }

  Future<void> syncAllEnabled() async {
    if (state.settings.googleDriveEnabled) await syncNowGoogleDrive();
    if (state.settings.oneDriveEnabled) await syncNowOneDrive();
    if (state.settings.iCloudEnabled && !kIsWeb) await syncNowICloud();
  }

  @override
  void dispose() {
    _pushDebounce?.cancel();
    _googleDriveSub?.cancel();
    _oneDriveSub?.cancel();
    _iCloudSub?.cancel();
    _googleDrive.dispose();
    _oneDrive.dispose();
    _iCloud.dispose();
    super.dispose();
  }
}

final syncHubProvider = StateNotifierProvider<SyncHubNotifier, SyncHubState>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  final appNotifier = ref.read(cardFlowProvider.notifier);
  return SyncHubNotifier(storage: storage, appNotifier: appNotifier);
});

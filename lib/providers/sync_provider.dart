import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/sync_envelope.dart';
import '../services/local_storage_service.dart';
import '../services/sync/icloud_sync_service.dart';
import '../services/sync/onedrive_sync_service.dart';
import '../services/sync/sync_backend.dart';
import 'app_state_provider.dart';

class SyncHubState {
  const SyncHubState({
    required this.settings,
    required this.iCloud,
    required this.oneDrive,
    this.recentLogs = const [],
  });

  final SyncSettings settings;
  final ProviderSyncStatus iCloud;
  final ProviderSyncStatus oneDrive;
  final List<String> recentLogs;

  SyncHubState copyWith({
    SyncSettings? settings,
    ProviderSyncStatus? iCloud,
    ProviderSyncStatus? oneDrive,
    List<String>? recentLogs,
  }) {
    return SyncHubState(
      settings: settings ?? this.settings,
      iCloud: iCloud ?? this.iCloud,
      oneDrive: oneDrive ?? this.oneDrive,
      recentLogs: recentLogs ?? this.recentLogs,
    );
  }
}

class SyncHubNotifier extends StateNotifier<SyncHubState> {
  SyncHubNotifier({
    required LocalStorageService storage,
    required CardFlowNotifier appNotifier,
    ICloudSyncService? iCloudService,
    OneDriveSyncService? oneDriveService,
  })  : _storage = storage,
        _appNotifier = appNotifier,
        _iCloud = iCloudService ?? ICloudSyncService(),
        _oneDrive = oneDriveService ?? OneDriveSyncService(),
        super(
          SyncHubState(
            settings: storage.loadSyncSettings(),
            iCloud: const ProviderSyncStatus(type: SyncProviderType.iCloud),
            oneDrive: const ProviderSyncStatus(type: SyncProviderType.oneDrive),
          ),
        ) {
    _init();
  }

  final LocalStorageService _storage;
  final CardFlowNotifier _appNotifier;
  final ICloudSyncService _iCloud;
  final OneDriveSyncService _oneDrive;

  Timer? _pushDebounce;
  StreamSubscription<SyncEnvelope>? _iCloudSub;
  StreamSubscription<SyncEnvelope>? _oneDriveSub;

  Future<void> _init() async {
    final s = state.settings;
    _iCloud.updateCustomFolderPath(s.iCloudWindowsFolderPath);
    _oneDrive.updateConfig(
      clientId: s.oneDriveClientId,
      tenantId: s.oneDriveTenantId,
      localFolderPath: s.oneDriveLocalFolderPath,
      pollIntervalSeconds: s.pollIntervalSeconds,
    );

    _appNotifier.onLocalMutation = (envelope) {
      if (!state.settings.autoSyncOnEdit) return;
      _pushDebounce?.cancel();
      _pushDebounce = Timer(const Duration(milliseconds: 1200), () {
        pushEnabledBackends(envelope);
      });
    };

    await _refreshStatuses();
    if (s.iCloudEnabled) _attachICloudWatcher();
    if (s.oneDriveEnabled) _attachOneDriveWatcher();
  }

  void _addLog(String message) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final next = ['[$ts] $message', ...state.recentLogs].take(12).toList();
    state = state.copyWith(recentLogs: next);
  }

  Future<void> _refreshStatuses() async {
    final s = state.settings;
    final iCloudAvail = await _iCloud.isAvailable();
    final odSignedIn = await _oneDrive.isSignedIn();
    final odEmail = await _oneDrive.getSignedInUserEmail();
    final odAvail = await _oneDrive.isAvailable();

    state = state.copyWith(
      iCloud: state.iCloud.copyWith(
        state: !s.iCloudEnabled
            ? SyncConnectionState.disabled
            : (iCloudAvail ? SyncConnectionState.ready : SyncConnectionState.needsSetup),
        message: !s.iCloudEnabled
            ? '비활성화됨'
            : (iCloudAvail
                ? '실시간 감시 활성화됨'
                : 'iCloud 컨테이너 또는 Windows iCloud 폴더를 지정해 주세요'),
        accountOrPath: _iCloud.resolvedFolderPath ?? 'iCloud Drive 앱 컨테이너',
        isSignedIn: iCloudAvail,
      ),
      oneDrive: state.oneDrive.copyWith(
        state: !s.oneDriveEnabled
            ? SyncConnectionState.disabled
            : (odAvail ? SyncConnectionState.ready : SyncConnectionState.needsSetup),
        message: !s.oneDriveEnabled
            ? '비활성화됨'
            : (odSignedIn
                ? 'Graph 실시간 동기화 준비됨 (${s.pollIntervalSeconds}초 간격)'
                : (odAvail
                    ? 'Windows OneDrive 로컬 폴더 실시간 감시 중'
                    : 'Microsoft 로그인 또는 로컬 폴더를 지정해 주세요')),
        accountOrPath: odEmail ?? _oneDrive.resolvedLocalFolder,
        isSignedIn: odSignedIn,
      ),
    );
  }

  Future<void> updateSettings(SyncSettings next) async {
    await _storage.saveSyncSettings(next);
    state = state.copyWith(settings: next);

    _iCloud.updateCustomFolderPath(next.iCloudWindowsFolderPath);
    _oneDrive.updateConfig(
      clientId: next.oneDriveClientId,
      tenantId: next.oneDriveTenantId,
      localFolderPath: next.oneDriveLocalFolderPath,
      pollIntervalSeconds: next.pollIntervalSeconds,
    );

    if (next.iCloudEnabled) {
      _attachICloudWatcher();
    } else {
      await _iCloudSub?.cancel();
      _iCloudSub = null;
    }

    if (next.oneDriveEnabled) {
      _attachOneDriveWatcher();
    } else {
      await _oneDriveSub?.cancel();
      _oneDriveSub = null;
    }

    await _refreshStatuses();
  }

  void _attachICloudWatcher() {
    _iCloudSub?.cancel();
    _iCloudSub = _iCloud.watchRemoteChanges().listen((remote) async {
      await _appNotifier.mergeRemoteEnvelope(remote);
      final now = DateTime.now();
      state = state.copyWith(
        iCloud: state.iCloud.copyWith(
          state: SyncConnectionState.synced,
          message: 'iCloud 변경사항 실시간 반영됨',
          lastSyncedAt: now,
        ),
      );
      _addLog('iCloud에서 다른 기기(${remote.deviceName}) 변경사항을 병합했습니다.');
    });
  }

  void _attachOneDriveWatcher() {
    _oneDriveSub?.cancel();
    _oneDriveSub = _oneDrive.watchRemoteChanges().listen((remote) async {
      await _appNotifier.mergeRemoteEnvelope(remote);
      final now = DateTime.now();
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.synced,
          message: 'OneDrive 변경사항 실시간 반영됨',
          lastSyncedAt: now,
        ),
      );
      _addLog('OneDrive에서 다른 기기(${remote.deviceName}) 변경사항을 병합했습니다.');
    });
  }

  Future<String> signInOneDrive() async {
    try {
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.syncing,
          message: 'Microsoft 계정 로그인 중...',
        ),
      );
      final res = await _oneDrive.startOAuthSignIn();
      if (res != 'BROWSER_LAUNCHED') {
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
    _addLog('OneDrive 모바일 OAuth 코드 연결 완료');
  }

  Future<void> signOutOneDrive() async {
    await _oneDrive.signOut();
    await _refreshStatuses();
    _addLog('OneDrive 계정 로그아웃 완료');
  }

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
      final now = DateTime.now();
      state = state.copyWith(
        iCloud: state.iCloud.copyWith(
          state: SyncConnectionState.synced,
          message: 'iCloud 동기화 완료',
          lastSyncedAt: now,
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
      final now = DateTime.now();
      state = state.copyWith(
        oneDrive: state.oneDrive.copyWith(
          state: SyncConnectionState.synced,
          message: 'OneDrive 동기화 완료',
          lastSyncedAt: now,
          isSignedIn: await _oneDrive.isSignedIn(),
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

  Future<void> pushEnabledBackends(SyncEnvelope envelope) async {
    if (state.settings.iCloudEnabled) {
      try {
        await _iCloud.push(envelope);
        state = state.copyWith(
          iCloud: state.iCloud.copyWith(
            state: SyncConnectionState.synced,
            message: 'iCloud 자동 동기화됨',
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

    if (state.settings.oneDriveEnabled) {
      try {
        await _oneDrive.push(envelope);
        state = state.copyWith(
          oneDrive: state.oneDrive.copyWith(
            state: SyncConnectionState.synced,
            message: 'OneDrive 자동 동기화됨',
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
  }

  Future<void> syncAllEnabled() async {
    if (state.settings.iCloudEnabled) await syncNowICloud();
    if (state.settings.oneDriveEnabled) await syncNowOneDrive();
  }

  @override
  void dispose() {
    _pushDebounce?.cancel();
    _iCloudSub?.cancel();
    _oneDriveSub?.cancel();
    _iCloud.dispose();
    _oneDrive.dispose();
    super.dispose();
  }
}

final syncHubProvider = StateNotifierProvider<SyncHubNotifier, SyncHubState>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  final appNotifier = ref.read(cardFlowProvider.notifier);
  return SyncHubNotifier(storage: storage, appNotifier: appNotifier);
});

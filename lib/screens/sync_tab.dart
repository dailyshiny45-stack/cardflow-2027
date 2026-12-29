import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/web_bridge.dart';
import '../providers/analytics_provider.dart';
import '../providers/app_state_provider.dart';
import '../providers/sync_provider.dart';
import '../services/excel_export_service.dart';
import '../services/sync/sync_backend.dart';
import '../widgets/common_cards.dart';
import '../widgets/file_io_helper.dart';

class SyncTab extends ConsumerStatefulWidget {
  const SyncTab({super.key});

  @override
  ConsumerState<SyncTab> createState() => _SyncTabState();
}

class _SyncTabState extends ConsumerState<SyncTab> {
  final _gdClientIdCtrl = TextEditingController();
  final _odClientIdCtrl = TextEditingController();
  final _mobileCodeCtrl = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _gdClientIdCtrl.dispose();
    _odClientIdCtrl.dispose();
    _mobileCodeCtrl.dispose();
    super.dispose();
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '-';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  (Color, Color, String) _statusStyle(ProviderSyncStatus st) {
    return switch (st.state) {
      SyncConnectionState.synced => (AppColors.emeraldSoft, AppColors.emeraldDark, '실시간 동기화됨'),
      SyncConnectionState.syncing => (AppColors.primarySoft, AppColors.primaryDark, '동기화 중...'),
      SyncConnectionState.ready => (const Color(0xFFE0F2FE), const Color(0xFF0369A1), '연결 준비됨'),
      SyncConnectionState.needsSetup => (AppColors.amberSoft, AppColors.amberDark, '설정 필요'),
      SyncConnectionState.error => (AppColors.roseSoft, AppColors.roseDark, '오류'),
      SyncConnectionState.disabled => (AppColors.surfaceMuted, AppColors.inkMuted, '비활성화'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(cardFlowProvider);
    final analytics = ref.watch(analyticsSummaryProvider);
    final syncState = ref.watch(syncHubProvider);
    final syncNotifier = ref.read(syncHubProvider.notifier);
    final appNotifier = ref.read(cardFlowProvider.notifier);

    if (!_loaded) {
      _gdClientIdCtrl.text = syncState.settings.googleDriveClientId;
      _odClientIdCtrl.text = syncState.settings.oneDriveClientId;
      _loaded = true;
    }

    final (gdBg, gdFg, gdLabel) = _statusStyle(syncState.googleDrive);
    final (odBg, odFg, odLabel) = _statusStyle(syncState.oneDrive);
    final (icBg, icFg, icLabel) = _statusStyle(syncState.iCloud);
    final cloudOnly = syncState.settings.cloudOnlyStorage;
    final webUri = syncNotifier.currentWebCallbackUri;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ===== Storage Privacy Header (Cloud-Only vs Local Cache) =====
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillBadge(
                        text: '내 Google Drive · OneDrive 전용 실시간 저장',
                        bg: Color(0xFFE0F2FE),
                        fg: Color(0xFF0369A1),
                      ),
                      SizedBox(height: 6),
                      Text('Google Drive · OneDrive 실시간 동기화 허브',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                      Text(
                        '외부 앱 서버에 데이터를 저장하지 않고, 오직 내 Google Drive / OneDrive 계정에만 실시간 저장·동기화합니다.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      PillBadge(
                        text: cloudOnly
                            ? '🔒 드라이브 전용 저장 (로컬 미저장)'
                            : (appState.lastLocalSavedAt != null
                                ? '● 로컬+클라우드 (${_formatTime(appState.lastLocalSavedAt)})'
                                : '● 로컬 자동 저장 활성화됨'),
                        bg: cloudOnly ? AppColors.indigoSoft : AppColors.emeraldSoft,
                        fg: cloudOnly ? AppColors.indigoDark : AppColors.emeraldDark,
                        borderColor: cloudOnly ? const Color(0xFFC7D2FE) : const Color(0xFFA7F3D0),
                      ),
                      FilledButton.icon(
                        onPressed: () => syncNotifier.syncAllEnabled(),
                        icon: const Icon(Icons.sync, size: 15),
                        label: const Text('지금 전체 동기화', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                value: cloudOnly,
                contentPadding: EdgeInsets.zero,
                title: const Text('클라우드 전용 저장 모드 (Google Drive / OneDrive에만 저장)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: const Text(
                  '켜면 브라우저/기기에 금융 데이터를 남기지 않고 연결된 드라이브에만 저장합니다. (로그인하지 않으면 새로고침 시 초기화됩니다)',
                  style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                ),
                onChanged: (v) =>
                    syncNotifier.updateSettings(syncState.settings.copyWith(cloudOnlyStorage: v)),
              ),
              SwitchListTile(
                value: syncState.settings.autoSyncOnEdit,
                contentPadding: EdgeInsets.zero,
                title: const Text('데이터 수정 시 자동 실시간 푸시 (1.2초 디바운스 · 15초 실시간 감지)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '현재 기기: ${appState.envelope.deviceName} · 리비전 #${appState.envelope.revision} · 동시 수정 시 항목별 최신 타임스탬프 자동 병합',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                ),
                onChanged: (v) =>
                    syncNotifier.updateSettings(syncState.settings.copyWith(autoSyncOnEdit: v)),
              ),
              if (kIsWeb && webUri.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('이 웹 앱의 OAuth 리다이렉트 URI (Google/Azure 콘솔에 1회 등록)',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            SelectableText(webUri,
                                style: const TextStyle(fontSize: 11.5, color: AppColors.primaryDark)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '리다이렉트 URI 복사',
                        icon: const Icon(Icons.copy, size: 17),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: webUri));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('OAuth 리다이렉트 URI가 복사되었습니다.')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ===== Google Drive & OneDrive Real-Time Sync Cards =====
        ResponsiveGrid(
          mobileCols: 1,
          tabletCols: 2,
          desktopCols: 2,
          children: [
            // 1) Google Drive Card
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.emeraldSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.add_to_drive_rounded, color: AppColors.emeraldDark),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Google Drive 실시간 동기화',
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                            Text('내 Google Drive 비공개 앱 폴더에 직접 저장',
                                style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                          ],
                        ),
                      ),
                      PillBadge(text: gdLabel, bg: gdBg, fg: gdFg),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    value: syncState.settings.googleDriveEnabled,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Google Drive 실시간 동기화 활성화',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(syncState.googleDrive.message,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary)),
                    onChanged: (v) => syncNotifier
                        .updateSettings(syncState.settings.copyWith(googleDriveEnabled: v)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _gdClientIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Google OAuth 2.0 Web Client ID',
                            hintText: 'xxxx.apps.googleusercontent.com',
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          await syncNotifier.updateSettings(
                            syncState.settings
                                .copyWith(googleDriveClientId: _gdClientIdCtrl.text.trim()),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Google Client ID가 저장되었습니다.')),
                            );
                          }
                        },
                        child: const Text('저장', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (syncState.googleDrive.accountOrPath != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '연결 대상: ${syncState.googleDrive.accountOrPath}',
                      style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (syncState.googleDrive.lastSyncedAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '마지막 동기화: ${_formatTime(syncState.googleDrive.lastSyncedAt)}',
                      style: const TextStyle(fontSize: 11, color: AppColors.emeraldDark),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!syncState.googleDrive.isSignedIn || kIsWeb)
                        FilledButton.icon(
                          onPressed: () async {
                            await syncNotifier.updateSettings(
                              syncState.settings
                                  .copyWith(googleDriveClientId: _gdClientIdCtrl.text.trim()),
                            );
                            try {
                              await syncNotifier.signInGoogleDrive();
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Google Drive 로그인 오류: $e')),
                                );
                              }
                            }
                          },
                          style: FilledButton.styleFrom(backgroundColor: AppColors.emeraldDark),
                          icon: const Icon(Icons.login, size: 15),
                          label: const Text('Google 로그인', style: TextStyle(fontSize: 12)),
                        ),
                      if (syncState.googleDrive.isSignedIn)
                        OutlinedButton.icon(
                          onPressed: () => syncNotifier.signOutGoogleDrive(),
                          icon: const Icon(Icons.logout, size: 15),
                          label: const Text('로그아웃', style: TextStyle(fontSize: 12)),
                        ),
                      FilledButton.icon(
                        onPressed: () => syncNotifier.syncNowGoogleDrive(),
                        icon: const Icon(Icons.sync, size: 15),
                        label: const Text('지금 동기화', style: TextStyle(fontSize: 12)),
                      ),
                      if (!kIsWeb && !isNativeIOS)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final dir = await FileIoHelper.pickDirectory(
                              dialogTitle: 'Google Drive 로컬 폴더 선택',
                            );
                            if (dir != null) {
                              await syncNotifier.updateSettings(
                                syncState.settings.copyWith(
                                  googleDriveLocalFolderPath: dir,
                                  googleDriveEnabled: true,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.folder_open, size: 15),
                          label: const Text('로컬 폴더', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // 2) OneDrive Card
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.cloud_sync_rounded, color: AppColors.sky),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('OneDrive 실시간 동기화',
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                            Text('내 OneDrive AppFolder에 직접 저장 (전 기기)',
                                style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                          ],
                        ),
                      ),
                      PillBadge(text: odLabel, bg: odBg, fg: odFg),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    value: syncState.settings.oneDriveEnabled,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('OneDrive 실시간 동기화 활성화',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(syncState.oneDrive.message,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary)),
                    onChanged: (v) =>
                        syncNotifier.updateSettings(syncState.settings.copyWith(oneDriveEnabled: v)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _odClientIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Microsoft Entra ID (Azure) Client ID',
                            hintText: '웹·iPhone·iPad·Windows 공통 OAuth ID',
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          await syncNotifier.updateSettings(
                            syncState.settings.copyWith(oneDriveClientId: _odClientIdCtrl.text.trim()),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('OneDrive Client ID가 저장되었습니다.')),
                            );
                          }
                        },
                        child: const Text('저장', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (syncState.oneDrive.accountOrPath != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '연결 대상: ${syncState.oneDrive.accountOrPath}',
                      style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (syncState.oneDrive.lastSyncedAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '마지막 동기화: ${_formatTime(syncState.oneDrive.lastSyncedAt)}',
                      style: const TextStyle(fontSize: 11, color: AppColors.emeraldDark),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!syncState.oneDrive.isSignedIn)
                        FilledButton.icon(
                          onPressed: () async {
                            await syncNotifier.updateSettings(
                              syncState.settings
                                  .copyWith(oneDriveClientId: _odClientIdCtrl.text.trim()),
                            );
                            try {
                              final res = await syncNotifier.signInOneDrive();
                              if (res == 'BROWSER_LAUNCHED' && context.mounted) {
                                _showMobileAuthCodeDialog(context, syncNotifier);
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('OneDrive 로그인 오류: $e')),
                                );
                              }
                            }
                          },
                          style: FilledButton.styleFrom(backgroundColor: AppColors.sky),
                          icon: const Icon(Icons.login, size: 15),
                          label: const Text('Microsoft 로그인', style: TextStyle(fontSize: 12)),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: () => syncNotifier.signOutOneDrive(),
                          icon: const Icon(Icons.logout, size: 15),
                          label: const Text('로그아웃', style: TextStyle(fontSize: 12)),
                        ),
                      FilledButton.icon(
                        onPressed: () => syncNotifier.syncNowOneDrive(),
                        icon: const Icon(Icons.sync, size: 15),
                        label: const Text('지금 동기화', style: TextStyle(fontSize: 12)),
                      ),
                      if (!kIsWeb && !isNativeIOS)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final dir = await FileIoHelper.pickDirectory(
                              dialogTitle: 'Windows OneDrive 동기화 폴더 선택',
                            );
                            if (dir != null) {
                              await syncNotifier.updateSettings(
                                syncState.settings.copyWith(
                                  oneDriveLocalFolderPath: dir,
                                  oneDriveEnabled: true,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.folder_open, size: 15),
                          label: const Text('로컬 폴더', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ===== Native iCloud Card (iPhone / iPad / Windows) =====
        if (!kIsWeb) ...[
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.cloud_done_rounded, color: AppColors.primary),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('iCloud 실시간 동기화',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                          Text('iPhone · iPad 네이티브 + Windows iCloud Drive 폴더',
                              style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                        ],
                      ),
                    ),
                    PillBadge(text: icLabel, bg: icBg, fg: icFg),
                  ],
                ),
                SwitchListTile(
                  value: syncState.settings.iCloudEnabled,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('iCloud 실시간 동기화 활성화',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text(syncState.iCloud.message,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary)),
                  onChanged: (v) =>
                      syncNotifier.updateSettings(syncState.settings.copyWith(iCloudEnabled: v)),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => syncNotifier.syncNowICloud(),
                      icon: const Icon(Icons.sync, size: 15),
                      label: const Text('iCloud 지금 동기화', style: TextStyle(fontSize: 12)),
                    ),
                    if (!isNativeIOS)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final dir = await FileIoHelper.pickDirectory(
                            dialogTitle: 'iCloud Drive 동기화 폴더 선택',
                          );
                          if (dir != null) {
                            await syncNotifier.updateSettings(
                              syncState.settings.copyWith(
                                iCloudWindowsFolderPath: dir,
                                iCloudEnabled: true,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.folder_open, size: 15),
                        label: const Text('iCloud 폴더 지정', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // ===== Export / Import + Multi-sheet XLSX =====
        SectionCard(
          backgroundColor: AppColors.surfaceMuted,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('전체 분석 리포트 내보내기 및 JSON 백업 · 복원',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text(
                '엑셀 리포트에는 [이용내역], [2027_할부예측], [카테고리통계] 3개 시트가 함께 저장됩니다.',
                style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      final bytes = ExcelExportService.buildAnalysisReportXlsx(
                        transactions: appState.transactions,
                        analytics: analytics,
                      );
                      final path = await FileIoHelper.saveOrShareBytes(
                        bytes: bytes,
                        fileName: 'CardFlow_2027_분석리포트.xlsx',
                      );
                      if (path != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('3개 시트 엑셀 분석 리포트를 내보냈습니다.')),
                        );
                      }
                    },
                    style: FilledButton.styleFrom(backgroundColor: AppColors.emeraldDark),
                    icon: const Icon(Icons.table_chart, size: 15),
                    label: const Text('분석 엑셀(.xlsx) 내보내기', style: TextStyle(fontSize: 12)),
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      final jsonStr = appNotifier.exportBackupJson();
                      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
                      final path = await FileIoHelper.saveOrShareBytes(
                        bytes: bytes,
                        fileName: 'CardFlow_2027_백업.json',
                      );
                      if (path != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('JSON 백업 파일을 저장/공유했습니다.')),
                        );
                      }
                    },
                    style: FilledButton.styleFrom(backgroundColor: AppColors.inkPrimary),
                    icon: const Icon(Icons.save_alt, size: 15),
                    label: const Text('JSON 백업 / 공유', style: TextStyle(fontSize: 12)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final text = await FileIoHelper.pickJsonFileText();
                      if (text == null) return;
                      final ok = await appNotifier.importBackupJson(text);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok
                                ? '백업 파일에서 데이터를 성공적으로 복원했습니다.'
                                : '올바른 CardFlow JSON 백업 파일이 아닙니다.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.folder_open, size: 15),
                    label: const Text('JSON 복원', style: TextStyle(fontSize: 12)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final bytes = ExcelExportService.buildSampleStatementXlsx();
                      await FileIoHelper.saveOrShareBytes(
                        bytes: bytes,
                        fileName: 'CardFlow_샘플_카드이용내역서.xlsx',
                      );
                    },
                    icon: const Icon(Icons.file_present, size: 15),
                    label: const Text('샘플 엑셀 저장', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ===== Sync Activity Log =====
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Expanded(
                    child: Text('실시간 동기화 활동 로그',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  ),
                  PillBadge(
                    text: 'Zero-Server Privacy',
                    bg: AppColors.emeraldSoft,
                    fg: AppColors.emeraldDark,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (syncState.recentLogs.isEmpty)
                const Text(
                  '아직 클라우드 동기화 기록이 없습니다. 위에서 Google Drive 또는 OneDrive를 연결해 주세요.',
                  style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                )
              else
                for (final log in syncState.recentLogs)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(log,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary)),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showMobileAuthCodeDialog(BuildContext context, SyncHubNotifier syncNotifier) async {
    _mobileCodeCtrl.clear();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('OneDrive 로그인 완료 코드 입력',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: _mobileCodeCtrl,
          decoration: const InputDecoration(
            labelText: '리다이렉트 URL 또는 인증 코드',
            hintText: 'cardflow2027://auth/onedrive?code=...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(
            onPressed: () async {
              final raw = _mobileCodeCtrl.text.trim();
              if (raw.isEmpty) return;
              Navigator.pop(ctx);
              try {
                await syncNotifier.completeMobileOneDriveCode(raw);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('코드 인증 실패: $e')),
                  );
                }
              }
            },
            child: const Text('연결 완료'),
          ),
        ],
      ),
    );
  }
}

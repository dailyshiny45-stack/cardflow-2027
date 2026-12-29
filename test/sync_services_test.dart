import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cardflow_2027/models/card_transaction.dart';
import 'package:cardflow_2027/models/sync_envelope.dart';
import 'package:cardflow_2027/providers/app_state_provider.dart';
import 'package:cardflow_2027/providers/sync_provider.dart';
import 'package:cardflow_2027/services/local_storage_service.dart';
import 'package:cardflow_2027/services/sync/icloud_sync_service.dart';
import 'package:cardflow_2027/services/sync/onedrive_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Phase 4: Real-Time iCloud & OneDrive Sync', () {
    test('iCloud local folder watcher syncs bidirectional changes between two devices', () async {
      final tempDir = await Directory.systemTemp.createTemp('cardflow_icloud_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final deviceA = ICloudSyncService(windowsFolderPath: tempDir.path);
      final deviceB = ICloudSyncService(windowsFolderPath: tempDir.path);
      addTearDown(() async {
        await deviceA.dispose();
        await deviceB.dispose();
      });

      expect(await deviceA.isAvailable(), isTrue);

      final received = Completer<SyncEnvelope>();
      final sub = deviceB.watchRemoteChanges().listen((env) {
        if (!received.isCompleted) received.complete(env);
      });
      addTearDown(sub.cancel);

      // Wait briefly for OS directory watcher registration
      await Future<void>.delayed(const Duration(milliseconds: 120));

      final now = DateTime.now().toUtc();
      final envA = SyncEnvelope.empty(deviceId: 'iphone-1', deviceName: 'iPhone 16 Pro').copyWith(
        revision: 5,
        updatedAt: now,
        transactions: [
          CardTransaction(
            id: 'tx-ic-1',
            date: '2026-12-29',
            cardName: '신한카드',
            merchant: '마켓컬리',
            category: '장보기/마트',
            brandTag: '컬리',
            payType: '일시불',
            amount: 49000,
            updatedAt: now,
          ),
        ],
      );

      await deviceA.push(envA);
      final pulled = await deviceB.pull();
      expect(pulled, isNotNull);
      expect(pulled!.transactions.length, 1);
      expect(pulled.transactions.first.merchant, '마켓컬리');

      // Real-time stream also picks up the file update
      final streamed = await received.future.timeout(const Duration(seconds: 4));
      expect(streamed.transactions.first.id, 'tx-ic-1');
    });

    test('OneDrive Graph API push/pull with ETag 304 and local folder mirror works', () async {
      final tempDir = await Directory.systemTemp.createTemp('cardflow_od_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      String? storedBody;
      String currentETag = '"etag-v1"';

      final mockHttp = MockClient((req) async {
        if (req.url.toString().endsWith('/token')) {
          return http.Response(
            jsonEncode({
              'access_token': 'mock-access-token',
              'refresh_token': 'mock-refresh-token',
              'expires_in': 3600,
            }),
            200,
          );
        }
        if (req.url.toString().endsWith('/me')) {
          return http.Response(jsonEncode({'userPrincipalName': 'user@outlook.com'}), 200);
        }
        if (req.method == 'PUT' && req.url.toString().contains('/content')) {
          storedBody = utf8.decode(req.bodyBytes);
          currentETag = '"etag-v2"';
          return http.Response(jsonEncode({'eTag': currentETag}), 200);
        }
        if (req.method == 'GET' && req.url.toString().endsWith('cardflow_2027_state.json')) {
          if (req.headers['If-None-Match'] == currentETag) {
            return http.Response('', 304);
          }
          if (storedBody == null) return http.Response('', 404);
          return http.Response(jsonEncode({'eTag': currentETag}), 200);
        }
        if (req.method == 'GET' && req.url.toString().contains('/content')) {
          return http.Response(storedBody ?? '{}', 200);
        }
        return http.Response('Not found', 404);
      });

      final od = OneDriveSyncService(
        clientId: 'test-client-id',
        localFolderPath: tempDir.path,
        httpClient: mockHttp,
        enableSecureStorage: false,
      );
      addTearDown(od.dispose);

      final env = SyncEnvelope.empty(deviceId: 'win-1', deviceName: 'Windows PC').copyWith(
        revision: 2,
        updatedAt: DateTime.now().toUtc(),
        transactions: [
          CardTransaction(
            id: 'tx-od-1',
            date: '2026-12-29',
            cardName: '삼성카드',
            merchant: '쿠팡 로켓프레시',
            category: '장보기/마트',
            brandTag: '쿠팡',
            payType: '일시불',
            amount: 62000,
            updatedAt: DateTime.now().toUtc(),
          ),
        ],
      );

      // Push writes to local OneDrive folder even before OAuth sign-in
      await od.push(env);
      final mirrored = File(p.join(tempDir.path, OneDriveSyncService.kSyncFileName));
      expect(await mirrored.exists(), isTrue);

      final pulled = await od.pull();
      expect(pulled, isNotNull);
      expect(pulled!.transactions.first.merchant, '쿠팡 로켓프레시');
    });

    test('SyncHubNotifier merges remote updates into Riverpod state automatically', () async {
      final tempDir = await Directory.systemTemp.createTemp('cardflow_hub_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final storage = LocalStorageService(inMemory: true);
      await storage.init();
      final initial = await storage.loadEnvelope();
      final appNotifier = CardFlowNotifier(storage, initial);

      final iCloud = ICloudSyncService(windowsFolderPath: tempDir.path);
      final oneDrive = OneDriveSyncService(
        localFolderPath: tempDir.path,
        enableSecureStorage: false,
      );
      final hub = SyncHubNotifier(
        storage: storage,
        appNotifier: appNotifier,
        iCloudService: iCloud,
        oneDriveService: oneDrive,
      );
      addTearDown(hub.dispose);

      // Seed remote file from "iPad"
      final remoteEnv = SyncEnvelope.empty(deviceId: 'ipad-1', deviceName: 'iPad Air').copyWith(
        revision: 4,
        updatedAt: DateTime.now().toUtc(),
        transactions: [
          CardTransaction(
            id: 'tx-ipad-1',
            date: '2026-12-29',
            cardName: '현대카드',
            merchant: '넥슨 캐시',
            category: '쇼핑',
            brandTag: '넥슨',
            payType: '일시불',
            amount: 50000,
            updatedAt: DateTime.now().toUtc(),
          ),
        ],
      );
      await File(p.join(tempDir.path, ICloudSyncService.kSyncFileName))
          .writeAsString(remoteEnv.toPrettyJson());

      await hub.updateSettings(
        SyncSettings(iCloudEnabled: true, iCloudWindowsFolderPath: tempDir.path),
      );
      await hub.syncNowICloud();

      expect(appNotifier.state.transactions.length, 1);
      expect(appNotifier.state.transactions.first.merchant, '넥슨 캐시');
      expect(hub.state.iCloud.lastSyncedAt, isNotNull);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cardflow_2027/models/card_transaction.dart';
import 'package:cardflow_2027/models/sync_envelope.dart';
import 'package:cardflow_2027/providers/app_state_provider.dart';
import 'package:cardflow_2027/providers/sync_provider.dart';
import 'package:cardflow_2027/services/local_storage_service.dart';
import 'package:cardflow_2027/services/sync/google_drive_sync_service.dart';
import 'package:cardflow_2027/services/sync/icloud_sync_service.dart';
import 'package:cardflow_2027/services/sync/onedrive_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Phase 4: Real-Time Google Drive, OneDrive & iCloud Sync + Cloud-Only Mode', () {
    test('Cloud-Only mode ensures zero financial records are stored locally', () async {
      final storage = LocalStorageService(inMemory: true);
      await storage.init();

      final env = SyncEnvelope.empty(deviceId: 'web-1', deviceName: 'Web').copyWith(
        revision: 1,
        updatedAt: DateTime.now().toUtc(),
        transactions: [
          CardTransaction(
            id: 'secret-tx-1',
            date: '2026-12-29',
            cardName: '신한카드',
            merchant: '비공개 거래',
            category: '쇼핑',
            brandTag: '기타',
            payType: '일시불',
            amount: 99000,
            updatedAt: DateTime.now().toUtc(),
          ),
        ],
      );

      // Enable cloud-only storage mode
      await storage.saveSyncSettings(const SyncSettings(cloudOnlyStorage: true));
      await storage.saveEnvelope(env);

      // Reloading from local storage MUST return empty transactions
      final reloaded = await storage.loadEnvelope();
      expect(reloaded.transactions, isEmpty);
    });

    test('Google Drive REST API v3 creates, patches, and pulls from appDataFolder', () async {
      String? savedJson;
      var version = 1;

      final mockHttp = MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('/userinfo')) {
          return http.Response(jsonEncode({'email': 'me@gmail.com'}), 200);
        }
        if (req.method == 'GET' && url.contains('spaces=appDataFolder')) {
          if (savedJson == null) {
            return http.Response(jsonEncode({'files': []}), 200);
          }
          return http.Response(
            jsonEncode({
              'files': [
                {
                  'id': 'gd-file-123',
                  'name': 'cardflow_2027_state.json',
                  'modifiedTime': '2026-12-29T14:00:0${version}Z',
                  'md5Checksum': 'md5-v$version',
                }
              ]
            }),
            200,
          );
        }
        if (req.method == 'POST' && url.contains('uploadType=multipart')) {
          final body = utf8.decode(req.bodyBytes);
          final parts = body.split('--cardflow_2027_boundary');
          final jsonPart = parts[2].split('\r\n\r\n').last.trim();
          savedJson = jsonPart;
          version++;
          return http.Response(
            jsonEncode({
              'id': 'gd-file-123',
              'modifiedTime': '2026-12-29T14:00:0${version}Z',
              'md5Checksum': 'md5-v$version',
            }),
            200,
          );
        }
        if (req.method == 'PATCH' && url.contains('gd-file-123')) {
          savedJson = utf8.decode(req.bodyBytes);
          version++;
          return http.Response(
            jsonEncode({
              'id': 'gd-file-123',
              'modifiedTime': '2026-12-29T14:00:0${version}Z',
              'md5Checksum': 'md5-v$version',
            }),
            200,
          );
        }
        if (req.method == 'GET' && url.contains('gd-file-123?alt=media')) {
          return http.Response.bytes(utf8.encode(savedJson ?? '{}'), 200);
        }
        return http.Response('Not found', 404);
      });

      final gd = GoogleDriveSyncService(
        clientId: 'test-gd-client.apps.googleusercontent.com',
        httpClient: mockHttp,
        enableSecureStorage: false,
      );
      addTearDown(gd.dispose);

      await gd.completeWebTokenSignIn(accessToken: 'mock-gd-token', expiresInSeconds: 3600);
      expect(await gd.isSignedIn(), isTrue);
      expect(await gd.getSignedInUserEmail(), 'me@gmail.com');

      final env = SyncEnvelope.empty(deviceId: 'web-1', deviceName: 'iPhone Web').copyWith(
        revision: 2,
        updatedAt: DateTime.now().toUtc(),
        transactions: [
          CardTransaction(
            id: 'tx-gd-1',
            date: '2026-12-29',
            cardName: '현대카드',
            merchant: '배달의민족',
            category: '외식/배달',
            brandTag: '배민',
            payType: '일시불',
            amount: 28000,
            updatedAt: DateTime.now().toUtc(),
          ),
        ],
      );

      // Initial push creates file via multipart; second push patches existing file
      await gd.push(env);
      await gd.push(env.copyWith(revision: 3));

      final pulled = await gd.pull();
      expect(pulled, isNotNull);
      expect(pulled!.revision, 3);
      expect(pulled.transactions.first.merchant, '배달의민족');
    });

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
      expect(pulled!.transactions.first.merchant, '마켓컬리');

      final streamed = await received.future.timeout(const Duration(seconds: 4));
      expect(streamed.transactions.first.id, 'tx-ic-1');
    });

    test('OneDrive Graph API push/pull with local folder mirror works', () async {
      final tempDir = await Directory.systemTemp.createTemp('cardflow_od_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final od = OneDriveSyncService(
        clientId: 'test-client-id',
        localFolderPath: tempDir.path,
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

      final gd = GoogleDriveSyncService(
        localFolderPath: tempDir.path,
        enableSecureStorage: false,
      );
      final iCloud = ICloudSyncService(windowsFolderPath: tempDir.path);
      final oneDrive = OneDriveSyncService(
        localFolderPath: tempDir.path,
        enableSecureStorage: false,
      );
      final hub = SyncHubNotifier(
        storage: storage,
        appNotifier: appNotifier,
        googleDriveService: gd,
        iCloudService: iCloud,
        oneDriveService: oneDrive,
      );
      addTearDown(hub.dispose);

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
      await File(p.join(tempDir.path, GoogleDriveSyncService.kSyncFileName))
          .writeAsString(remoteEnv.toPrettyJson());

      await hub.updateSettings(
        SyncSettings(
          cloudOnlyStorage: true,
          googleDriveEnabled: true,
          googleDriveLocalFolderPath: tempDir.path,
        ),
      );
      await hub.syncNowGoogleDrive();

      expect(appNotifier.state.transactions.length, 1);
      expect(appNotifier.state.transactions.first.merchant, '넥슨 캐시');
      expect(hub.state.googleDrive.lastSyncedAt, isNotNull);
    });
  });
}

import 'package:cardflow_2027/app.dart';
import 'package:cardflow_2027/providers/app_state_provider.dart';
import 'package:cardflow_2027/providers/sync_provider.dart';
import 'package:cardflow_2027/services/local_storage_service.dart';
import 'package:cardflow_2027/services/sync/google_drive_sync_service.dart';
import 'package:cardflow_2027/services/sync/icloud_sync_service.dart';
import 'package:cardflow_2027/services/sync/onedrive_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Widget> _buildTestApp() async {
  final storage = LocalStorageService(inMemory: true);
  await storage.init();
  final initial = await storage.loadEnvelope();

  return ProviderScope(
    overrides: [
      localStorageServiceProvider.overrideWithValue(storage),
      initialEnvelopeProvider.overrideWithValue(initial),
      syncHubProvider.overrideWith((ref) {
        final notifier = ref.read(cardFlowProvider.notifier);
        return SyncHubNotifier(
          storage: storage,
          appNotifier: notifier,
          googleDriveService: GoogleDriveSyncService(enableSecureStorage: false),
          iCloudService: ICloudSyncService(),
          oneDriveService: OneDriveSyncService(enableSecureStorage: false),
        );
      }),
    ],
    child: const CardFlowApp(),
  );
}

void main() {
  group('Phase 3 & 5: Responsive Widget Tests (iPhone / iPad / Windows)', () {
    testWidgets('iPhone portrait: starts empty, loads sample, switches all 8 tabs with no overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(await _buildTestApp());
      await tester.pumpAndSettle();

      expect(find.text('CardFlow 2027'), findsOneWidget);
      expect(find.textContaining('데이터 없음'), findsOneWidget);

      // Load sample data
      await tester.tap(find.text('샘플 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text('샘플 데이터 (2026.12)'), findsOneWidget);
      expect(find.text('카드 이용내역 상세 (24건)'), findsOneWidget);

      // Navigate across all 9 tabs via horizontal ChoiceChips
      final tabLabels = [
        '예상 명세서',
        '할부·리볼빙',
        '소비·장보기',
        '2027 목돈·300만',
        '월 고정지출 분류',
        '통장 입금 관리',
        '카드 추천',
        '드라이브 동기화',
        '대시보드',
      ];
      for (final label in tabLabels) {
        final chip = find.widgetWithText(ChoiceChip, label);
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('iPad & Windows desktop layouts use NavigationRail and support interactive flows',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(await _buildTestApp());
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);

      // Load sample
      await tester.tap(find.text('샘플 불러오기'));
      await tester.pumpAndSettle();

      // Tab 2: 예상 명세서 -> verify baseline, edit fixed/grocery & per-month, and add simulated extra installment
      await tester.tap(find.text('예상 명세서'));
      await tester.pumpAndSettle();
      expect(find.textContaining('기본 조건: 추가 할부 없음'), findsOneWidget);

      // Edit global fixed expense & grocery and apply
      final fixedField = find.widgetWithText(TextField, '고정지출 (월세 제외)');
      await tester.ensureVisible(fixedField);
      await tester.enterText(fixedField, '320000');
      final groceryField = find.widgetWithText(TextField, '예상 장보기 (매월)');
      await tester.ensureVisible(groceryField);
      await tester.enterText(groceryField, '450000');
      final applyBtn = find.widgetWithText(FilledButton, '변경 사항 반영 (저장)');
      await tester.ensureVisible(applyBtn);
      await tester.tap(applyBtn);
      await tester.pumpAndSettle();
      expect(find.text('320,000원'), findsWidgets);
      expect(find.text('450,000원'), findsWidgets);

      // Add simulated extra installment
      final instNameField = find.widgetWithText(TextField, '할부 항목명');
      await Scrollable.ensureVisible(tester.element(instNameField), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.enterText(instNameField, '맥북 시뮬레이션');
      await tester.enterText(
        find.widgetWithText(TextField, '총 결제금액 (원)'),
        '1200000',
      );
      await tester.pumpAndSettle();
      final addInstBtn = find.widgetWithText(FilledButton, '할부 추가');
      await Scrollable.ensureVisible(tester.element(addInstBtn), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(addInstBtn);
      await tester.pumpAndSettle();
      expect(find.text('맥북 시뮬레이션'), findsWidgets);
      expect(find.textContaining('추가 할부 1건 시뮬레이션 적용 중'), findsOneWidget);

      // Edit January per-month override
      final editJanBtn = find.text('1월 금액 수정');
      await Scrollable.ensureVisible(tester.element(editJanBtn), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(editJanBtn);
      await tester.pumpAndSettle();
      final janRentField = find.widgetWithText(TextField, '월세');
      await Scrollable.ensureVisible(tester.element(janRentField), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.enterText(janRentField, '820000');
      final saveJanBtn = find.text('1월 수정 반영');
      await Scrollable.ensureVisible(tester.element(saveJanBtn), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(saveJanBtn);
      await tester.pumpAndSettle();
      expect(find.text('개별 수정됨'), findsOneWidget);
      expect(find.text('820,000원'), findsWidgets);
      expect(find.textContaining('카드사별 예상 청구금액'), findsOneWidget);
      expect(find.text('국민카드'), findsWidgets);
      expect(find.text('삼성카드'), findsWidgets);
      expect(find.text('현대카드'), findsWidgets);
      expect(find.text('롯데카드'), findsWidgets);

      // Tab 5: 2027 목돈·300만 -> switch Choice B
      await tester.tap(find.text('2027 목돈·300만'));
      await tester.pumpAndSettle();
      final choiceBFinder = find.textContaining('선택지 B');
      expect(choiceBFinder, findsOneWidget);
      await tester.ensureVisible(choiceBFinder);
      await tester.tap(choiceBFinder);
      await tester.pumpAndSettle();

      // Tab 6: 월 고정지출 분류 -> auto import from card transactions
      await tester.tap(find.text('월 고정지출 분류'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('카드 내역에서 자동 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text('SKT 이동통신요금'), findsOneWidget);

      // Tab 7: 통장 입금 관리 -> add manual deposit & toggle paid/unpaid
      await tester.tap(find.text('통장 입금 관리'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '입금자명 (거래처명)'),
        '(주)테스트상사',
      );
      await tester.enterText(
        find.widgetWithText(TextField, '금액 (원)'),
        '500000',
      );
      await tester.tap(find.widgetWithText(FilledButton, '추가'));
      await tester.pumpAndSettle();

      expect(find.text('(주)테스트상사'), findsOneWidget);
      expect(find.text('✓ 입금완료'), findsOneWidget);

      // Toggle to 미입금
      await tester.tap(find.text('✓ 입금완료'));
      await tester.pumpAndSettle();
      expect(find.text('미입금 있음'), findsOneWidget);

      // Tab 9: 드라이브 동기화 -> verify Google Drive, OneDrive & Cloud-Only mode
      await tester.tap(find.text('드라이브 동기화'));
      await tester.pumpAndSettle();
      expect(find.text('Google Drive 실시간 동기화'), findsOneWidget);
      expect(find.text('OneDrive 실시간 동기화'), findsOneWidget);
      expect(find.textContaining('클라우드 전용 저장 모드'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}

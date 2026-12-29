import 'package:cardflow_2027/core/constants/card_gorilla_catalog.dart';
import 'package:cardflow_2027/core/constants/categories.dart';
import 'package:cardflow_2027/models/card_transaction.dart';
import 'package:cardflow_2027/models/planner_config.dart';
import 'package:cardflow_2027/models/sync_envelope.dart';
import 'package:cardflow_2027/services/analytics_service.dart';
import 'package:cardflow_2027/services/local_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 1: Core Models, Analytics & Storage', () {
    test('Starts empty by default and loads 24 sample transactions accurately', () async {
      final storage = LocalStorageService(inMemory: true);
      await storage.init();
      final empty = await storage.loadEnvelope();
      expect(empty.transactions, isEmpty);
      expect(empty.sourceName, contains('데이터 없음'));

      final sample = defaultSampleTransactions();
      expect(sample.length, 24);

      final cfg = PlannerConfig.initial();
      final summary = AnalyticsService.computeAnalytics(sample, cfg);

      // Verify installment calculations (4 active installments: 150k*6, 210k*7, 180k*3, 120k*2)
      expect(summary.instCurrentMonth, 150000 + 210000 + 180000 + 120000);
      expect(summary.instRemainingTotal, 150000 * 6 + 210000 * 7 + 180000 * 3 + 120000 * 2);
      expect(summary.revolvingTotal, 1450000);
      expect(summary.monthly2027Inst.length, 12);
      expect(summary.monthly2027Inst[0].amount, 660000); // Jan 2027
      expect(summary.monthly2027Inst[7].amount, 0); // Aug 2027 = 0
      expect(summary.lastActiveMonth, 7);

      // Verify brand tags
      expect(classifyBrandType('넥슨 캐시충전', '쇼핑'), '넥슨');
      expect(classifyBrandType('쿠팡 로켓프레시', '장보기/마트'), '쿠팡');
      expect(classifyBrandType('배달의민족', '외식/배달'), '배민');
      expect(classifyBrandType('마켓컬리', '장보기/마트'), '컬리');
      expect(classifyBrandType('스타벅스 코리아', '카페/간식'), '외식');

      // Verify Card Gorilla 7 offers
      final offers = scoreCardGorillaOffers(summary.catTotals, summary.totalBillDec);
      expect(offers.length, 7);
      expect(offers.first.annualNet, greaterThan(0));
    });

    test('SavingsPlan computes Choice A/B/C and monthly overrides correctly', () {
      final sample = defaultSampleTransactions();
      final cfgA = PlannerConfig.initial().copyWith(janChoiceMode: 'A');
      final summary = AnalyticsService.computeAnalytics(sample, cfgA);
      final planA = AnalyticsService.computeSavingsPlan(summary, cfgA);

      expect(planA.monthlyRows.length, 12);
      expect(planA.janChoices.length, 3);
      expect(planA.monthlyRows[0].od, 3500000);
      expect(planA.febDecRows.length, 11);

      final cfgOverride = cfgA.copyWith(
        monthlyOverrides: {
          2: {'rent': 800000, 'grocery': 300000},
        },
      );
      final planOv = AnalyticsService.computeSavingsPlan(summary, cfgOverride);
      expect(planOv.monthlyRows[1].rent, 800000);
      expect(planOv.monthlyRows[1].grocery, 300000);
    });

    test('SyncEnvelope CRDT merge preserves concurrent device edits and tombstones', () async {
      final t1 = DateTime.utc(2026, 12, 29, 10, 0);
      final t2 = DateTime.utc(2026, 12, 29, 10, 5);

      final txPhone = CardTransaction(
        id: 'tx-1',
        date: '2026-12-29',
        cardName: '신한카드',
        merchant: '쿠팡',
        category: '쇼핑',
        brandTag: '쿠팡',
        payType: '일시불',
        amount: 35000,
        updatedAt: t1,
      );
      final txWin = CardTransaction(
        id: 'tx-2',
        date: '2026-12-29',
        cardName: '삼성카드',
        merchant: '이마트',
        category: '장보기/마트',
        brandTag: '기타',
        payType: '일시불',
        amount: 82000,
        updatedAt: t2,
      );

      final iphoneEnv = SyncEnvelope.empty(deviceId: 'iphone', deviceName: 'iPhone').copyWith(
        revision: 2,
        updatedAt: t1,
        transactions: [txPhone],
      );
      final winEnv = SyncEnvelope.empty(deviceId: 'win', deviceName: 'Windows').copyWith(
        revision: 3,
        updatedAt: t2,
        transactions: [txWin],
      );

      final merged = iphoneEnv.mergeWith(winEnv);
      expect(merged.transactions.length, 2);

      // Tombstone deletes tx-1 cleanly
      final deletedOnWin = merged.copyWith(
        transactions: [txWin],
        deletedTxIds: {'tx-1': DateTime.utc(2026, 12, 29, 10, 10)},
      );
      final mergedAfterDelete = iphoneEnv.mergeWith(deletedOnWin);
      expect(mergedAfterDelete.transactions.map((e) => e.id).toList(), ['tx-2']);

      // Persist & reload
      final storage = LocalStorageService(inMemory: true);
      await storage.init();
      await storage.saveEnvelope(mergedAfterDelete);
      final loaded = await storage.loadEnvelope();
      expect(loaded.transactions.length, 1);
      expect(loaded.transactions.first.merchant, '이마트');
    });
  });
}

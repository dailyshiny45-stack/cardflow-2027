import 'package:cardflow_2027/core/constants/card_gorilla_catalog.dart';
import 'package:cardflow_2027/core/constants/categories.dart';
import 'package:cardflow_2027/models/card_transaction.dart';
import 'package:cardflow_2027/models/fixed_expense_item.dart';
import 'package:cardflow_2027/models/planned_installment.dart';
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

    test('ExpectedStatement computes 1-12 month baseline and simulated extra installments accurately', () {
      final sample = defaultSampleTransactions();
      final baseCfg = PlannerConfig.initial().copyWith(
        monthlyIncome: 3500000,
        monthlyRent: 750000,
        expectedGroceryMonthly: 400000,
        janChoiceMode: 'A',
      );
      final fixedItems = [
        FixedExpenseItem(
          id: 'fx-1',
          category: '통신비',
          name: 'SKT',
          amount: 85000,
          updatedAt: DateTime.utc(2026, 12, 29),
        ),
        FixedExpenseItem(
          id: 'fx-2',
          category: '전기·가스',
          name: '관리비',
          amount: 115000,
          updatedAt: DateTime.utc(2026, 12, 29),
        ),
      ];
      final summary = AnalyticsService.computeAnalytics(sample, baseCfg);
      final plan = AnalyticsService.computeSavingsPlan(summary, baseCfg);

      // 1) Baseline: no new installments added
      final baseStmt = AnalyticsService.computeExpectedStatement(
        summary: summary,
        plan: plan,
        fixedItems: fixedItems,
        config: baseCfg,
      );
      expect(baseStmt.rows.length, 12);
      expect(baseStmt.sumAddedInstallment, 0);
      expect(baseStmt.activePlannedCount, 0);
      expect(baseStmt.baseFixedExRent, 200000);
      expect(baseStmt.rows[0].existingInstallment, 660000); // Jan existing
      expect(baseStmt.rows[7].existingInstallment, 0); // Aug existing = 0
      expect(baseStmt.rows[0].rent, 750000);
      expect(baseStmt.rows[0].expectedGrocery, 400000);
      expect(baseStmt.rows[0].revolvingInterest, summary.monthlyRevInterest);
      expect(baseStmt.rows[0].totalPayment, baseStmt.rows[0].baselineTotalPayment);

      // 2) Add simulated new installment: 1,200,000원 / 6 months starting March (3~8월, 200k/mo)
      const sim = PlannedInstallment(
        id: 'sim-1',
        name: '맥북 에어',
        totalAmount: 1200000,
        months: 6,
        startMonth: 3,
      );
      final simCfg = baseCfg.copyWith(
        plannedInstallments: const [sim],
        revolvingMonthlyPrincipal: 200000,
      );
      final simStmt = AnalyticsService.computeExpectedStatement(
        summary: summary,
        plan: plan,
        fixedItems: fixedItems,
        config: simCfg,
      );
      expect(simStmt.activePlannedCount, 1);
      expect(simStmt.sumAddedInstallment, 1200000);
      expect(simStmt.rows[1].addedInstallment, 0); // Feb
      expect(simStmt.rows[2].addedInstallment, 200000); // Mar
      expect(simStmt.rows[7].addedInstallment, 200000); // Aug
      expect(simStmt.rows[8].addedInstallment, 0); // Sep
      // Revolving balance decreases cleanly to 0 by August (1.45M / 200k = 8 months)
      expect(simStmt.revolvingEndBalanceDec, 0);
      expect(simStmt.rows[8].revolvingTotal, 0);

      // 3) Global fixed/overdraft overrides + per-month statementOverrides
      final editedCfg = simCfg.copyWith(
        expectedFixedMonthlyOverride: 320000,
        expectedOverdraftMonthlyOverride: 150000,
        statementOverrides: {
          1: {'grocery': 550000, 'rent': 800000, 'inst': 700000},
        },
      );
      final editedStmt = AnalyticsService.computeExpectedStatement(
        summary: summary,
        plan: plan,
        fixedItems: fixedItems,
        config: editedCfg,
      );
      expect(editedStmt.baseFixedExRent, 320000);
      expect(editedStmt.rows[0].fixedExpense, 320000);
      expect(editedStmt.rows[0].overdraftRepay, 150000);
      expect(editedStmt.rows[0].expectedGrocery, 550000);
      expect(editedStmt.rows[0].rent, 800000);
      expect(editedStmt.rows[0].existingInstallment, 700000);
      expect(editedStmt.rows[0].isCustomized, isTrue);
      expect(editedStmt.rows[1].isCustomized, isFalse);
      expect(editedStmt.customizedMonthCount, 1);

      // 4) JSON serialization preserves all Expected Statement edits & plannedInstallments
      final json = editedCfg.toJson();
      final decoded = PlannerConfig.fromJson(json);
      expect(decoded.revolvingMonthlyPrincipal, 200000);
      expect(decoded.expectedFixedMonthlyOverride, 320000);
      expect(decoded.expectedOverdraftMonthlyOverride, 150000);
      expect(decoded.statementOverrides[1]?['grocery'], 550000);
      expect(decoded.plannedInstallments.length, 1);
      expect(decoded.plannedInstallments.first.name, '맥북 에어');
      expect(decoded.plannedInstallments.first.amountForMonth(3), 200000);

      // 5) Per-card breakdown (국민, 삼성, 현대, 롯데) reconciles exactly with cardBillExpected
      expect(normalizeCardIssuer('KB국민 WE:SH'), '국민카드');
      expect(normalizeCardIssuer('삼성 iD카드'), '삼성카드');
      expect(normalizeCardIssuer('현대M카드'), '현대카드');
      expect(normalizeCardIssuer('LOCA 365'), '롯데카드');

      final now = DateTime.utc(2026, 12, 29);
      final multiCardTxs = [
        CardTransaction(
          id: 'kb-1',
          date: '2026-12-05',
          cardName: 'KB국민카드',
          merchant: '국민 할부',
          category: '쇼핑',
          brandTag: '기타',
          payType: '할부',
          amount: 100000,
          instTotal: 6,
          instCurrent: 1,
          updatedAt: now,
        ),
        CardTransaction(
          id: 'ss-1',
          date: '2026-12-06',
          cardName: '삼성카드',
          merchant: 'SKT 통신',
          category: '공과금/통신',
          brandTag: '기타',
          payType: '일시불',
          amount: 80000,
          isRecurring: true,
          updatedAt: now,
        ),
        CardTransaction(
          id: 'hd-1',
          date: '2026-12-07',
          cardName: '현대카드',
          merchant: '현대 리볼빙',
          category: '리볼빙/금융',
          brandTag: '기타',
          payType: '리볼빙',
          amount: 1200000,
          updatedAt: now,
        ),
        CardTransaction(
          id: 'lt-1',
          date: '2026-12-08',
          cardName: '롯데카드',
          merchant: '롯데마트',
          category: '장보기/마트',
          brandTag: '기타',
          payType: '일시불',
          amount: 200000,
          updatedAt: now,
        ),
      ];
      final mcCfg = PlannerConfig.initial().copyWith(
        expectedGroceryMonthly: 300000,
        plannedInstallments: const [
          PlannedInstallment(
            id: 'sim-kb',
            name: '국민 추가할부',
            totalAmount: 600000,
            months: 3,
            startMonth: 1,
            cardName: '국민카드',
          ),
        ],
      );
      final mcSummary = AnalyticsService.computeAnalytics(multiCardTxs, mcCfg);
      final mcPlan = AnalyticsService.computeSavingsPlan(mcSummary, mcCfg);
      final mcStmt = AnalyticsService.computeExpectedStatement(
        summary: mcSummary,
        plan: mcPlan,
        fixedItems: const [],
        config: mcCfg,
        transactions: multiCardTxs,
      );
      final janCards = {for (final c in mcStmt.rows[0].cardBreakdowns) c.issuer: c};
      expect(janCards['국민카드']?.existingInstallment, 100000);
      expect(janCards['국민카드']?.addedInstallment, 200000);
      expect(janCards['국민카드']?.total, 300000);
      expect(janCards['삼성카드']?.fixedExpense, 80000);
      expect(janCards['현대카드']?.revolving, mcSummary.monthlyRevInterest);
      expect(janCards['롯데카드']?.expectedGrocery, 300000);
      final sumAssigned =
          mcStmt.rows[0].cardBreakdowns.fold<int>(0, (s, c) => s + c.total) +
              mcStmt.rows[0].unassignedCardAmount;
      expect(sumAssigned, mcStmt.rows[0].cardBillExpected);
    });
  });
}

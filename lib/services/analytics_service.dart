import 'dart:math' as math;

import '../core/constants/categories.dart';
import '../core/utils/formatters.dart';
import '../models/analytics_summary.dart';
import '../models/card_transaction.dart';
import '../models/fixed_expense_item.dart';
import '../models/planner_config.dart';

class SavingsPlanResult {
  const SavingsPlanResult({
    required this.income,
    required this.rent,
    required this.autoFixedSum,
    required this.fixedExRent,
    required this.fixedBreakdownRows,
    required this.autoGrocery,
    required this.expectedGrocery,
    required this.janChoices,
    required this.activeMode,
    required this.monthlyRows,
    required this.sumRent,
    required this.sumFixed,
    required this.sumInst,
    required this.sumGrocery,
    required this.sumOd,
    required this.sumExp,
    required this.sumLeft,
    required this.janLumpsumEst,
    required this.janInst,
    required this.janTotalCardBill,
    required this.janPayFromWindfall,
    required this.overdraftMonthlyInt,
    required this.janCardRemainAfterWindfall,
    required this.minLivingJan,
    required this.maxLivingJan,
    required this.revPayA,
    required this.instPayA,
    required this.saveA,
    required this.netGainA,
    required this.revPayB,
    required this.janCardHelpB,
    required this.emergencyB,
    required this.netGainB,
    required this.netGainC,
    required this.overdraftCostYear,
    required this.febDecRows,
    required this.savings2027Final,
    required this.avgFebDec,
    required this.gapToTarget,
  });

  final int income;
  final int rent;
  final int autoFixedSum;
  final int fixedExRent;
  final List<FixedBreakdownEntry> fixedBreakdownRows;
  final int autoGrocery;
  final int expectedGrocery;
  final List<JanChoiceSummary> janChoices;
  final String activeMode;
  final List<MonthlyPlanRow> monthlyRows;
  final int sumRent;
  final int sumFixed;
  final int sumInst;
  final int sumGrocery;
  final int sumOd;
  final int sumExp;
  final int sumLeft;

  final int janLumpsumEst;
  final int janInst;
  final int janTotalCardBill;
  final int janPayFromWindfall;
  final int overdraftMonthlyInt;
  final int janCardRemainAfterWindfall;
  final int minLivingJan;
  final int maxLivingJan;

  final int revPayA;
  final int instPayA;
  final int saveA;
  final int netGainA;
  final int revPayB;
  final int janCardHelpB;
  final int emergencyB;
  final int netGainB;
  final int netGainC;
  final int overdraftCostYear;

  final List<FebDecSavingRow> febDecRows;
  final int savings2027Final;
  final int avgFebDec;
  final int gapToTarget;
}

class FixedBreakdownEntry {
  const FixedBreakdownEntry({
    required this.category,
    required this.names,
    required this.total,
  });

  final String category;
  final List<String> names;
  final int total;
}

class AnalyticsService {
  static AnalyticsSummary computeAnalytics(
    List<CardTransaction> txs,
    PlannerConfig config,
  ) {
    var lumpsum = 0;
    var instCurrentMonth = 0;
    var instRemainingTotal = 0;
    var revolvingTotal = 0;
    final catTotals = <String, int>{};
    final cardTotals = <String, int>{};
    final merchantMap = <String, _MerchantAcc>{};
    final installments = <ActiveInstallment>[];
    final recurringItems = <CardTransaction>[];

    for (final tx in txs) {
      final amt = tx.amount;
      if (tx.payType == '리볼빙') {
        revolvingTotal += amt;
      } else if (tx.payType == '할부') {
        instCurrentMonth += amt;
        final totalM = math.max(2, tx.instTotal);
        final currM = math.min(totalM, math.max(1, tx.instCurrent));
        final remMonths = math.max(0, totalM - currM);
        final remAmount = amt * remMonths;
        instRemainingTotal += remAmount;
        installments.add(
          ActiveInstallment(
            tx: tx,
            totalM: totalM,
            currM: currM,
            remMonths: remMonths,
            remAmount: remAmount,
          ),
        );
      } else {
        lumpsum += amt;
      }

      if (tx.payType != '리볼빙') {
        catTotals[tx.category] = (catTotals[tx.category] ?? 0) + amt;
        cardTotals[tx.cardName] = (cardTotals[tx.cardName] ?? 0) + amt;
        final acc = merchantMap.putIfAbsent(
          tx.merchant,
          () => _MerchantAcc(tx.merchant, tx.category),
        );
        acc.count += 1;
        acc.total += amt;
      }

      if (tx.isRecurring && tx.payType != '리볼빙') {
        recurringItems.add(tx);
      }
    }

    // 2027 Jan (m=1) to Dec (m=12) installment forecast assuming NO new installments
    final monthly2027Inst = <MonthlyInstallmentForecast>[];
    var inst2027Total = 0;
    var lastActiveMonth = 0;

    for (var m = 1; m <= 12; m++) {
      var sum = 0;
      final endingNames = <String>[];
      final activeTags = <String>{};
      for (final inst in installments) {
        if (m <= inst.remMonths) {
          sum += inst.tx.amount;
          activeTags.add(classifyBrandType(inst.tx.merchant, inst.tx.category));
          if (m == inst.remMonths) {
            endingNames.add(inst.tx.merchant);
          }
        }
      }
      if (sum > 0) lastActiveMonth = m;
      inst2027Total += sum;
      monthly2027Inst.add(
        MonthlyInstallmentForecast(
          month: m,
          label: '2027.${m.toString().padLeft(2, '0')}',
          amount: sum,
          savedVsDec: math.max(0, instCurrentMonth - sum),
          endingNames: endingNames,
          activeBrandTags: activeTags.toList(),
        ),
      );
    }

    final totalBillDec = lumpsum + instCurrentMonth;
    final monthlyRevInterest = (revolvingTotal * (config.revolvingApr / 100) / 12).round();

    // Grocery & dining calculations
    final groceryTxs = txs
        .where((t) => t.category == '장보기/마트' && t.payType != '리볼빙')
        .toList();
    final groceryTotal = groceryTxs.fold<int>(0, (s, t) => s + t.amount);
    final diningTotal = (catTotals['외식/배달'] ?? 0) + (catTotals['카페/간식'] ?? 0);

    final saveWeekly = (groceryTotal * 0.15).round();
    final saveDelivery = (diningTotal * 0.30 * 0.55).round();
    final saveMartCard = math.min(groceryTotal * 0.10, 20000.0).round();

    final groceryMonthlySave =
        (config.groceryCheckWeekly ? saveWeekly : 0) +
        (config.groceryCheckDelivery ? saveDelivery : 0) +
        (config.groceryCheckCard ? saveMartCard : 0);

    final recurringTotal = recurringItems.fold<int>(0, (s, t) => s + t.amount);
    final cutSet = config.cutRecurringIds.toSet();
    final recurringCutMonthly = recurringItems
        .where((t) => cutSet.contains(t.id))
        .fold<int>(0, (s, t) => s + t.amount);

    // Brand summary (쿠팡, 배민, 컬리, 외식, 넥슨)
    const brandLabels = <String, String>{
      '쿠팡': '쿠팡',
      '배민': '배민',
      '컬리': '컬리',
      '외식': '외식 · 카페',
      '넥슨': '넥슨 · 게임',
    };
    final brandSum = <String, int>{for (final k in kTrackedBrands) k: 0};
    final brandCnt = <String, int>{for (final k in kTrackedBrands) k: 0};
    for (final tx in txs) {
      if (tx.payType == '리볼빙') continue;
      final bt = classifyBrandType(tx.merchant, tx.category);
      if (brandSum.containsKey(bt)) {
        brandSum[bt] = brandSum[bt]! + tx.amount;
        brandCnt[bt] = brandCnt[bt]! + 1;
      }
    }
    final brandStats = kTrackedBrands
        .map(
          (k) => BrandStat(
            key: k,
            label: brandLabels[k]!,
            sum: brandSum[k]!,
            count: brandCnt[k]!,
          ),
        )
        .toList();
    final brandGrandTotal = brandStats.fold<int>(0, (s, b) => s + b.sum);

    final merchantTop5 = merchantMap.values
        .map(
          (a) => MerchantStat(
            name: a.name,
            count: a.count,
            total: a.total,
            category: a.category,
          ),
        )
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return AnalyticsSummary(
      lumpsum: lumpsum,
      instCurrentMonth: instCurrentMonth,
      instRemainingTotal: instRemainingTotal,
      revolvingTotal: revolvingTotal,
      totalBillDec: totalBillDec,
      monthlyRevInterest: monthlyRevInterest,
      catTotals: catTotals,
      cardTotals: cardTotals,
      merchantTop5: merchantTop5.take(5).toList(),
      installments: installments,
      monthly2027Inst: monthly2027Inst,
      inst2027Total: inst2027Total,
      lastActiveMonth: lastActiveMonth,
      groceryTxs: groceryTxs,
      groceryTotal: groceryTotal,
      diningTotal: diningTotal,
      saveWeekly: saveWeekly,
      saveDelivery: saveDelivery,
      saveMartCard: saveMartCard,
      groceryMonthlySave: groceryMonthlySave,
      recurringItems: recurringItems,
      recurringTotal: recurringTotal,
      recurringCutMonthly: recurringCutMonthly,
      brandStats: brandStats,
      brandGrandTotal: brandGrandTotal,
    );
  }

  static SavingsPlanResult computeSavingsPlan(
    AnalyticsSummary d,
    PlannerConfig config,
  ) {
    final income = math.max(0, config.monthlyIncome);
    final rent = math.max(0, config.monthlyRent);
    final extraFixed = math.max(0, config.extraFixedManual);
    final target = config.targetSavings;
    final trimPct = config.extraTrimPct / 100.0;

    // 1) Fixed expenses breakdown (excluding rent)
    final cutSet = config.cutRecurringIds.toSet();
    final activeRecurring = d.recurringItems.where((i) => !cutSet.contains(i.id)).toList();
    final fixedCatMap = <String, _FixedAcc>{};
    for (final item in activeRecurring) {
      final cat = item.category.isNotEmpty ? item.category : '기타 고정지출';
      final acc = fixedCatMap.putIfAbsent(cat, () => _FixedAcc());
      acc.total += item.amount;
      if (acc.names.length < 2) acc.names.add(item.merchant);
    }
    if (extraFixed > 0) {
      fixedCatMap['직접 입력 고정비'] = _FixedAcc(total: extraFixed, names: ['보험·관리비·기타']);
    }
    final fixedBreakdownRows = fixedCatMap.entries
        .map((e) => FixedBreakdownEntry(category: e.key, names: e.value.names, total: e.value.total))
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    final autoFixedSum = math.max(0, d.recurringTotal - d.recurringCutMonthly);
    final fixedExRent = autoFixedSum + extraFixed;

    // 2) Expected monthly grocery
    final autoGrocery = math.max(
      0,
      d.groceryTotal -
          (config.groceryCheckWeekly ? d.saveWeekly : 0) -
          (config.groceryCheckCard ? d.saveMartCard : 0),
    );
    final expectedGrocery = config.expectedGroceryMonthly > 0
        ? config.expectedGroceryMonthly
        : autoGrocery;

    // 3) Jan choices A / B / C
    final wAmt = math.max(0, config.windfallAmount);
    final janCardGoal = math.max(0, config.janCardOverride);
    final odApr = config.overdraftApr;
    final odMonthIntFull = (wAmt * (odApr / 100) / 12).round();
    final minOdNeeded = math.max(0, (rent + janCardGoal) - income);

    final choiceA = JanChoiceSummary(
      mode: 'A',
      title: '선택지 A · 마통 300만 방어 + 균등상환',
      badge: '추천 안정형',
      desc:
          '1월 부족분은 마통(${fmtMan(wAmt)})으로 방어, 2~12월 매달 원금 약 ${fmtMan((wAmt / 11).round())} + 이자 균등 상환',
      janOdDraw: wAmt,
      monthlyRepay: (wAmt / 11).round() + odMonthIntFull,
    );
    final choiceB = JanChoiceSummary(
      mode: 'B',
      title: '선택지 B · 마통 최소 인출 + 빠른 완납',
      badge: '이자 최소화',
      desc:
          '수입(${fmtMan(income)})으로 먼저 결제 후 부족분 약 ${fmtMan(minOdNeeded)}만 최소 인출, 2~4월 내 빠르게 상환',
      janOdDraw: minOdNeeded,
      monthlyRepay: minOdNeeded > 0
          ? (minOdNeeded / 3).round() + (minOdNeeded * (odApr / 100) / 12).round()
          : 0,
    );
    final choiceC = JanChoiceSummary(
      mode: 'C',
      title: '선택지 C · 이자만 납부 + 12월 일시상환',
      badge: '현금흐름형',
      desc:
          '마통(${fmtMan(wAmt)})으로 1월을 넘기고, 2~12월은 이자(${fmtKRW(odMonthIntFull)}/월)만 내며 저축 후 연말 정산',
      janOdDraw: wAmt,
      monthlyRepay: odMonthIntFull,
    );

    final choiceMap = {'A': choiceA, 'B': choiceB, 'C': choiceC};
    final activeMode = choiceMap.containsKey(config.janChoiceMode) ? config.janChoiceMode : 'A';
    final modeCfg = choiceMap[activeMode]!;

    var sumRent = 0;
    var sumFixed = 0;
    var sumInst = 0;
    var sumGrocery = 0;
    var sumOd = 0;
    var sumExp = 0;
    var sumLeft = 0;

    final monthlyRows = d.monthly2027Inst.map((m) {
      final ov = config.monthlyOverrides[m.month] ?? const {};
      final rowRent = ov['rent'] ?? rent;
      final rowFixed = ov['fixed'] ?? fixedExRent;
      final rowInst = ov['inst'] ?? m.amount;
      final rowGrocery = ov['grocery'] ?? expectedGrocery;
      final defaultOd = m.month == 1
          ? modeCfg.janOdDraw
          : (activeMode == 'B' && m.month > 4 ? 0 : modeCfg.monthlyRepay);
      final rowOd = ov['od'] ?? defaultOd;

      final odExpense = m.month == 1 ? 0 : rowOd;
      final totalExp = m.month == 1
          ? (rowRent + janCardGoal)
          : (rowRent + rowFixed + rowInst + rowGrocery + odExpense);
      final effectiveIncome = m.month == 1 ? (income + rowOd) : income;
      final left = effectiveIncome - totalExp;

      sumRent += rowRent;
      sumFixed += rowFixed;
      sumInst += rowInst;
      sumGrocery += rowGrocery;
      sumOd += odExpense;
      sumExp += totalExp;
      sumLeft += left;

      return MonthlyPlanRow(
        month: m.month,
        label: m.label,
        rent: rowRent,
        fixedExRent: rowFixed,
        inst: rowInst,
        grocery: rowGrocery,
        od: rowOd,
        odExpense: odExpense,
        totalExp: totalExp,
        left: left,
      );
    }).toList();

    // 4) January 2027 card bill + windfall strategies
    final janInst = d.monthly2027Inst[0].amount;
    final discretionaryBase = math.max(0, d.lumpsum - d.recurringTotal - d.groceryTotal);
    final extraTrimAmt = (discretionaryBase * trimPct).round();
    final janLumpsumEst = math.max(
      0,
      d.lumpsum - d.groceryMonthlySave - d.recurringCutMonthly - extraTrimAmt,
    );
    final janTotalCardBill = janLumpsumEst + janInst + d.monthlyRevInterest;

    final isOverdraft = config.windfallSource == 'overdraft';
    final payRatio = config.janCardPayRatio.clamp(0, 100) / 100.0;
    final janPayFromWindfall =
        math.min(wAmt * payRatio, (janTotalCardBill + d.revolvingTotal).toDouble()).round();
    final overdraftMonthlyInt = isOverdraft ? (wAmt * (odApr / 100) / 12).round() : 0;

    final janCardRemainAfterWindfall =
        math.max<int>(0, janTotalCardBill - math.min<int>(janPayFromWindfall, janTotalCardBill));
    final minLivingJan = math.max<int>(250000, expectedGrocery > 0 ? expectedGrocery : 350000);
    final maxLivingJan = math.max<int>(
      0,
      income - rent - fixedExRent - janCardRemainAfterWindfall - overdraftMonthlyInt,
    );

    final revPayA = math.min(wAmt, d.revolvingTotal);
    final remAfterRevA = wAmt - revPayA;
    final instPayA = math.min(remAfterRevA, d.instRemainingTotal);
    final saveA = remAfterRevA - instPayA;
    final revIntSavedA = (revPayA * (config.revolvingApr / 100)).round();
    final overdraftCostYear = isOverdraft ? (wAmt * (odApr / 100)).round() : 0;
    final netGainA =
        revIntSavedA + (instPayA * 0.04).round() + (saveA * 0.032).round() - overdraftCostYear;

    final revPayB = math.min(wAmt, d.revolvingTotal);
    final janCardHelpB = math.min(wAmt - revPayB, janTotalCardBill);
    final emergencyB = math.max(0, wAmt - revPayB - janCardHelpB);
    final netGainB =
        (revPayB * (config.revolvingApr / 100)).round() +
        (emergencyB * 0.032).round() -
        overdraftCostYear;

    final netGainC =
        (wAmt * 0.032).round() -
        (math.min(wAmt, d.revolvingTotal) * (config.revolvingApr / 100)).round() -
        overdraftCostYear;

    // 5) Feb-Dec monthly savings forecast
    final febDecRows = <FebDecSavingRow>[];
    var runningTotal = 0;
    for (var i = 1; i < 12; i++) {
      final m = d.monthly2027Inst[i];
      final monthFixedTotal = rent + fixedExRent + expectedGrocery + m.amount + overdraftMonthlyInt;
      final monthSave = math.max(0, income - monthFixedTotal);
      runningTotal += monthSave;
      febDecRows.add(
        FebDecSavingRow(
          month: m.month,
          label: m.label,
          inst: m.amount,
          save: monthSave,
          cum: runningTotal,
        ),
      );
    }

    final avgFebDec = (runningTotal / 11).round();
    final gapToTarget = math.max(0, target - avgFebDec);

    return SavingsPlanResult(
      income: income,
      rent: rent,
      autoFixedSum: autoFixedSum,
      fixedExRent: fixedExRent,
      fixedBreakdownRows: fixedBreakdownRows,
      autoGrocery: autoGrocery,
      expectedGrocery: expectedGrocery,
      janChoices: [choiceA, choiceB, choiceC],
      activeMode: activeMode,
      monthlyRows: monthlyRows,
      sumRent: sumRent,
      sumFixed: sumFixed,
      sumInst: sumInst,
      sumGrocery: sumGrocery,
      sumOd: sumOd,
      sumExp: sumExp,
      sumLeft: sumLeft,
      janLumpsumEst: janLumpsumEst,
      janInst: janInst,
      janTotalCardBill: janTotalCardBill,
      janPayFromWindfall: janPayFromWindfall,
      overdraftMonthlyInt: overdraftMonthlyInt,
      janCardRemainAfterWindfall: janCardRemainAfterWindfall,
      minLivingJan: minLivingJan,
      maxLivingJan: maxLivingJan,
      revPayA: revPayA,
      instPayA: instPayA,
      saveA: saveA,
      netGainA: netGainA,
      revPayB: revPayB,
      janCardHelpB: janCardHelpB,
      emergencyB: emergencyB,
      netGainB: netGainB,
      netGainC: netGainC,
      overdraftCostYear: overdraftCostYear,
      febDecRows: febDecRows,
      savings2027Final: runningTotal,
      avgFebDec: avgFebDec,
      gapToTarget: gapToTarget,
    );
  }

  /// Computes the 2027 Jan-Dec Expected Statement ("예상 명세서") combining:
  /// - Existing installments (assuming NO new installments by default)
  /// - Optional simulated added installments ([PlannerConfig.plannedInstallments])
  /// - Revolving interest + optional monthly principal repayment
  /// - Fixed expenses (preferring user's Fixed Expenses tab items if populated, else auto-detected)
  /// - Expected monthly grocery budget (synced from Spending / Savings tabs)
  /// - Overdraft interest & repayment schedule (synced from 2027 Savings choice A/B/C)
  /// - Monthly rent
  static Map<String, int> _allocateByWeights(int total, Map<String, int> weights) {
    if (total <= 0 || weights.isEmpty) return const {};
    var sumW = 0;
    for (final w in weights.values) {
      if (w > 0) sumW += w;
    }
    if (sumW <= 0) return const {};
    final out = <String, int>{};
    var assigned = 0;
    String? maxKey;
    var maxWeight = -1;
    weights.forEach((k, w) {
      if (w <= 0) return;
      final share = (total * w) ~/ sumW;
      out[k] = share;
      assigned += share;
      if (w > maxWeight) {
        maxWeight = w;
        maxKey = k;
      }
    });
    if (maxKey != null && assigned < total) {
      out[maxKey!] = (out[maxKey!] ?? 0) + (total - assigned);
    }
    return out;
  }

  static ExpectedStatementResult computeExpectedStatement({
    required AnalyticsSummary summary,
    required SavingsPlanResult plan,
    required List<FixedExpenseItem> fixedItems,
    required PlannerConfig config,
    List<CardTransaction> transactions = const [],
  }) {
    final income = math.max(0, config.monthlyIncome);
    final hasCustomFixedList = fixedItems.isNotEmpty;
    final autoFixedExRent = hasCustomFixedList
        ? fixedItems.fold<int>(0, (s, e) => s + e.amount)
        : plan.fixedExRent;
    final baseFixedExRent = config.expectedFixedMonthlyOverride ?? autoFixedExRent;
    final fixedSourceLabel = config.expectedFixedMonthlyOverride != null
        ? '예상 명세서 직접 수정'
        : hasCustomFixedList
            ? '월 고정지출 분류 탭 (${fixedItems.length}건)'
            : '카드 자동감지 + 직접입력 고정비';

    // Card-issuer weights derived from uploaded card statements
    final cutSet = config.cutRecurringIds.toSet();
    final recurringWeightsByCard = <String, int>{};
    for (final tx in summary.recurringItems) {
      if (cutSet.contains(tx.id)) continue;
      final issuer = normalizeCardIssuer(tx.cardName);
      recurringWeightsByCard[issuer] = (recurringWeightsByCard[issuer] ?? 0) + tx.amount;
    }
    final groceryWeightsByCard = <String, int>{};
    for (final tx in summary.groceryTxs) {
      final issuer = normalizeCardIssuer(tx.cardName);
      groceryWeightsByCard[issuer] = (groceryWeightsByCard[issuer] ?? 0) + tx.amount;
    }
    final revolvingWeightsByCard = <String, int>{};
    final uploadedBillByCard = <String, int>{};
    for (final tx in transactions) {
      final issuer = normalizeCardIssuer(tx.cardName);
      if (tx.payType == '리볼빙') {
        revolvingWeightsByCard[issuer] = (revolvingWeightsByCard[issuer] ?? 0) + tx.amount;
      } else {
        uploadedBillByCard[issuer] = (uploadedBillByCard[issuer] ?? 0) + tx.amount;
      }
    }

    final activePlanned = config.plannedInstallments.where((p) => p.enabled).toList();
    var runningRevBalance = math.max(0, summary.revolvingTotal);
    final monthlyRevPrincipalTarget = math.max(0, config.revolvingMonthlyPrincipal);

    final rows = <ExpectedStatementMonthRow>[];
    var sumExistingInst = 0;
    var sumAddedInst = 0;
    var sumRevolving = 0;
    var sumRevInterest = 0;
    var sumRevPrincipal = 0;
    var sumFixed = 0;
    var sumGrocery = 0;
    var sumOverdraft = 0;
    var sumRent = 0;
    var sumCardExpected = 0;
    var sumBaselineTotal = 0;
    var sumTotalPayment = 0;
    var sumRemaining = 0;

    for (var m = 1; m <= 12; m++) {
      final instForecast = summary.monthly2027Inst[m - 1];
      final planRow = plan.monthlyRows[m - 1];
      final ov = config.monthlyOverrides[m] ?? const {};
      final stOv = config.statementOverrides[m] ?? const {};

      // 1) Existing installments (zero new installments baseline, overridable per month)
      final existingInst = stOv['inst'] ?? instForecast.amount;
      final existingDetails = <ExpectedStatementLineItem>[];
      final rawExistingInstByCard = <String, int>{};
      for (final inst in summary.installments) {
        if (m <= inst.remMonths) {
          final nextRound = inst.currM + m;
          final issuer = normalizeCardIssuer(inst.tx.cardName);
          rawExistingInstByCard[issuer] =
              (rawExistingInstByCard[issuer] ?? 0) + inst.tx.amount;
          existingDetails.add(
            ExpectedStatementLineItem(
              name: inst.tx.merchant,
              detail: '$issuer · $nextRound/${inst.totalM}회차${m == inst.remMonths ? ' (종료)' : ''}',
              amount: inst.tx.amount,
            ),
          );
        }
      }
      final existingInstByCard = stOv.containsKey('inst')
          ? _allocateByWeights(existingInst, rawExistingInstByCard)
          : rawExistingInstByCard;

      // 2) Optional simulated extra installments
      var addedInst = 0;
      final addedDetails = <ExpectedStatementLineItem>[];
      final addedInstByCard = <String, int>{};
      for (final p in activePlanned) {
        final amt = p.amountForMonth(m);
        if (amt > 0) {
          final round = (m - p.startMonth) + 1;
          final issuer = normalizeCardIssuer(p.cardName);
          addedInst += amt;
          addedInstByCard[issuer] = (addedInstByCard[issuer] ?? 0) + amt;
          addedDetails.add(
            ExpectedStatementLineItem(
              name: p.name,
              detail: '$issuer · $round/${p.months}회차 (추가 시뮬레이션)',
              amount: amt,
            ),
          );
        }
      }

      // 3) Revolving interest + optional principal repayment (overridable per month)
      var autoRevInterest = 0;
      var autoRevPrincipal = 0;
      if (runningRevBalance > 0) {
        autoRevInterest = (runningRevBalance * (config.revolvingApr / 100.0) / 12.0).round();
        autoRevPrincipal = math.min(runningRevBalance, monthlyRevPrincipalTarget);
      }
      int revInterest;
      int revPrincipal;
      int revTotal;
      if (stOv.containsKey('revolving')) {
        revTotal = math.max(0, stOv['revolving']!);
        revInterest = math.min(revTotal, autoRevInterest);
        revPrincipal = math.max(0, revTotal - revInterest);
        runningRevBalance = math.max(0, runningRevBalance - revPrincipal);
      } else {
        revInterest = autoRevInterest;
        revPrincipal = autoRevPrincipal;
        revTotal = revInterest + revPrincipal;
        runningRevBalance = math.max(0, runningRevBalance - revPrincipal);
      }
      final revByCard = _allocateByWeights(revTotal, revolvingWeightsByCard);

      // 4) Fixed expenses (excluding rent)
      final fixed = stOv['fixed'] ??
          (config.expectedFixedMonthlyOverride ?? (ov['fixed'] ?? autoFixedExRent));
      final fixedByCard = _allocateByWeights(fixed, recurringWeightsByCard);

      // 5) Expected grocery
      final grocery = stOv['grocery'] ?? (ov['grocery'] ?? plan.expectedGrocery);
      final groceryByCard = _allocateByWeights(grocery, groceryWeightsByCard);

      // 6) Overdraft interest / repayment
      final defaultOd = config.expectedOverdraftMonthlyOverride ?? planRow.odExpense;
      final overdraft = stOv['od'] ?? defaultOd;

      // 7) Monthly rent
      final rent = stOv['rent'] ?? planRow.rent;

      final cardExpected = existingInst + addedInst + revTotal + fixed + grocery;
      final nonCardExpected = rent + overdraft;
      final baselineTotal = existingInst + revTotal + fixed + grocery + overdraft + rent;
      final totalPayment = baselineTotal + addedInst;
      final remaining = income - totalPayment;

      // Build per-card breakdown: always include 국민·삼성·현대·롯데 first, then any other active cards
      final allIssuers = <String>{
        ...kMajorCardIssuers,
        ...existingInstByCard.keys,
        ...addedInstByCard.keys,
        ...revByCard.keys,
        ...fixedByCard.keys,
        ...groceryByCard.keys,
      };
      CardIssuerMonthlyBreakdown buildCard(String issuer, bool isMajor) {
        final eInst = existingInstByCard[issuer] ?? 0;
        final aInst = addedInstByCard[issuer] ?? 0;
        final rev = revByCard[issuer] ?? 0;
        final fx = fixedByCard[issuer] ?? 0;
        final gr = groceryByCard[issuer] ?? 0;
        return CardIssuerMonthlyBreakdown(
          issuer: issuer,
          existingInstallment: eInst,
          addedInstallment: aInst,
          revolving: rev,
          fixedExpense: fx,
          expectedGrocery: gr,
          total: eInst + aInst + rev + fx + gr,
          uploadedBillTotal: uploadedBillByCard[issuer] ?? 0,
          isMajor: isMajor,
        );
      }

      final majorCards = kMajorCardIssuers.map((iss) => buildCard(iss, true)).toList();
      final otherCards = allIssuers
          .where((iss) => !kMajorCardIssuers.contains(iss))
          .map((iss) => buildCard(iss, false))
          .where((c) => c.total > 0)
          .toList()
        ..sort((a, b) => b.total.compareTo(a.total));
      final cardBreakdowns = [...majorCards, ...otherCards];
      final assignedCardSum = cardBreakdowns.fold<int>(0, (s, c) => s + c.total);
      final unassignedCardAmount = math.max(0, cardExpected - assignedCardSum);

      sumExistingInst += existingInst;
      sumAddedInst += addedInst;
      sumRevolving += revTotal;
      sumRevInterest += revInterest;
      sumRevPrincipal += revPrincipal;
      sumFixed += fixed;
      sumGrocery += grocery;
      sumOverdraft += overdraft;
      sumRent += rent;
      sumCardExpected += cardExpected;
      sumBaselineTotal += baselineTotal;
      sumTotalPayment += totalPayment;
      sumRemaining += remaining;

      rows.add(
        ExpectedStatementMonthRow(
          month: m,
          label: '2027.${m.toString().padLeft(2, '0')}',
          existingInstallment: existingInst,
          addedInstallment: addedInst,
          revolvingInterest: revInterest,
          revolvingPrincipal: revPrincipal,
          revolvingTotal: revTotal,
          revolvingEndBalance: runningRevBalance,
          fixedExpense: fixed,
          expectedGrocery: grocery,
          overdraftRepay: overdraft,
          rent: rent,
          cardBillExpected: cardExpected,
          nonCardExpected: nonCardExpected,
          baselineTotalPayment: baselineTotal,
          totalPayment: totalPayment,
          remainingAfterPayment: remaining,
          endingInstallmentNames: instForecast.endingNames,
          existingInstallmentDetails: existingDetails,
          addedInstallmentDetails: addedDetails,
          cardBreakdowns: cardBreakdowns,
          unassignedCardAmount: unassignedCardAmount,
          isCustomized: stOv.isNotEmpty,
        ),
      );
    }

    var peakRow = rows.first;
    var lowestRow = rows.first;
    for (final r in rows) {
      if (r.totalPayment > peakRow.totalPayment) peakRow = r;
      if (r.totalPayment < lowestRow.totalPayment) lowestRow = r;
    }

    return ExpectedStatementResult(
      rows: rows,
      monthlyIncome: income,
      autoFixedExRent: autoFixedExRent,
      baseFixedExRent: baseFixedExRent,
      fixedSourceLabel: fixedSourceLabel,
      baseExpectedGrocery: plan.expectedGrocery,
      baseRent: math.max(0, config.monthlyRent),
      revolvingStartBalance: math.max(0, summary.revolvingTotal),
      revolvingEndBalanceDec: runningRevBalance,
      activeOverdraftMode: plan.activeMode,
      activePlannedCount: activePlanned.length,
      customizedMonthCount: rows.where((r) => r.isCustomized).length,
      sumExistingInstallment: sumExistingInst,
      sumAddedInstallment: sumAddedInst,
      sumRevolving: sumRevolving,
      sumRevolvingInterest: sumRevInterest,
      sumRevolvingPrincipal: sumRevPrincipal,
      sumFixed: sumFixed,
      sumGrocery: sumGrocery,
      sumOverdraft: sumOverdraft,
      sumRent: sumRent,
      sumCardExpected: sumCardExpected,
      sumBaselineTotal: sumBaselineTotal,
      sumTotalPayment: sumTotalPayment,
      avgMonthlyTotal: (sumTotalPayment / 12).round(),
      sumRemaining: sumRemaining,
      peakMonthRow: peakRow,
      lowestMonthRow: lowestRow,
    );
  }
}

class CardIssuerMonthlyBreakdown {
  const CardIssuerMonthlyBreakdown({
    required this.issuer,
    required this.existingInstallment,
    required this.addedInstallment,
    required this.revolving,
    required this.fixedExpense,
    required this.expectedGrocery,
    required this.total,
    this.uploadedBillTotal = 0,
    required this.isMajor,
  });

  final String issuer;
  final int existingInstallment;
  final int addedInstallment;
  final int revolving;
  final int fixedExpense;
  final int expectedGrocery;
  final int total;
  final int uploadedBillTotal;
  final bool isMajor;
}

class ExpectedStatementLineItem {
  const ExpectedStatementLineItem({
    required this.name,
    required this.detail,
    required this.amount,
  });

  final String name;
  final String detail;
  final int amount;
}

class ExpectedStatementMonthRow {
  const ExpectedStatementMonthRow({
    required this.month,
    required this.label,
    required this.existingInstallment,
    required this.addedInstallment,
    required this.revolvingInterest,
    required this.revolvingPrincipal,
    required this.revolvingTotal,
    required this.revolvingEndBalance,
    required this.fixedExpense,
    required this.expectedGrocery,
    required this.overdraftRepay,
    required this.rent,
    required this.cardBillExpected,
    required this.nonCardExpected,
    required this.baselineTotalPayment,
    required this.totalPayment,
    required this.remainingAfterPayment,
    required this.endingInstallmentNames,
    required this.existingInstallmentDetails,
    required this.addedInstallmentDetails,
    this.cardBreakdowns = const [],
    this.unassignedCardAmount = 0,
    this.isCustomized = false,
  });

  final int month;
  final String label;
  final int existingInstallment;
  final int addedInstallment;
  final int revolvingInterest;
  final int revolvingPrincipal;
  final int revolvingTotal;
  final int revolvingEndBalance;
  final int fixedExpense;
  final int expectedGrocery;
  final int overdraftRepay;
  final int rent;
  final int cardBillExpected;
  final int nonCardExpected;
  final int baselineTotalPayment;
  final int totalPayment;
  final int remainingAfterPayment;
  final List<String> endingInstallmentNames;
  final List<ExpectedStatementLineItem> existingInstallmentDetails;
  final List<ExpectedStatementLineItem> addedInstallmentDetails;
  final List<CardIssuerMonthlyBreakdown> cardBreakdowns;
  final int unassignedCardAmount;
  final bool isCustomized;
}

class ExpectedStatementResult {
  const ExpectedStatementResult({
    required this.rows,
    required this.monthlyIncome,
    required this.autoFixedExRent,
    required this.baseFixedExRent,
    required this.fixedSourceLabel,
    required this.baseExpectedGrocery,
    required this.baseRent,
    required this.revolvingStartBalance,
    required this.revolvingEndBalanceDec,
    required this.activeOverdraftMode,
    required this.activePlannedCount,
    required this.customizedMonthCount,
    required this.sumExistingInstallment,
    required this.sumAddedInstallment,
    required this.sumRevolving,
    required this.sumRevolvingInterest,
    required this.sumRevolvingPrincipal,
    required this.sumFixed,
    required this.sumGrocery,
    required this.sumOverdraft,
    required this.sumRent,
    required this.sumCardExpected,
    required this.sumBaselineTotal,
    required this.sumTotalPayment,
    required this.avgMonthlyTotal,
    required this.sumRemaining,
    required this.peakMonthRow,
    required this.lowestMonthRow,
  });

  final List<ExpectedStatementMonthRow> rows;
  final int monthlyIncome;
  final int autoFixedExRent;
  final int baseFixedExRent;
  final String fixedSourceLabel;
  final int baseExpectedGrocery;
  final int baseRent;
  final int revolvingStartBalance;
  final int revolvingEndBalanceDec;
  final String activeOverdraftMode;
  final int activePlannedCount;
  final int customizedMonthCount;
  final int sumExistingInstallment;
  final int sumAddedInstallment;
  final int sumRevolving;
  final int sumRevolvingInterest;
  final int sumRevolvingPrincipal;
  final int sumFixed;
  final int sumGrocery;
  final int sumOverdraft;
  final int sumRent;
  final int sumCardExpected;
  final int sumBaselineTotal;
  final int sumTotalPayment;
  final int avgMonthlyTotal;
  final int sumRemaining;
  final ExpectedStatementMonthRow peakMonthRow;
  final ExpectedStatementMonthRow lowestMonthRow;
}

class _MerchantAcc {
  _MerchantAcc(this.name, this.category);
  final String name;
  final String category;
  int count = 0;
  int total = 0;
}

class _FixedAcc {
  _FixedAcc({this.total = 0, List<String>? names}) : names = names ?? [];
  int total;
  final List<String> names;
}

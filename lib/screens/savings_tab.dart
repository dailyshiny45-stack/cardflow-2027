import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/analytics_summary.dart';
import '../providers/analytics_provider.dart';
import '../providers/app_state_provider.dart';
import '../services/analytics_service.dart';
import '../widgets/common_cards.dart';

class SavingsTab extends ConsumerWidget {
  const SavingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(cardFlowProvider);
    final cfg = appState.config;
    final d = ref.watch(analyticsSummaryProvider);
    final plan = ref.watch(savingsPlanProvider);
    final notifier = ref.read(cardFlowProvider.notifier);

    final isOverdraft = cfg.windfallSource == 'overdraft';
    final wAmt = cfg.windfallAmount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ===== PART 1: 2027년 1-12월 예상 지출 및 잔액 표 + 마통 300만 선택지 A/B/C =====
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 10,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillBadge(text: '2027년 1월 ~ 12월 예상 지출', bg: AppColors.indigoSoft, fg: AppColors.indigoDark),
                      SizedBox(height: 6),
                      Text('월세 · 고정지출 · 할부 · 장보기 · 마통 통합 잔액 표',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      Text('총 수입(기본 350만원)에서 월세 75만원·고정지출·할부·장보기·마통 상환을 뺀 매달 남는 금액입니다.',
                          style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldDark,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('2027년 연간 남는 돈 (예상)',
                            style: TextStyle(fontSize: 11, color: Color(0xFFD1FAE5))),
                        Text(
                          '${plan.sumLeft >= 0 ? '' : '-'}${fmtKRW(plan.sumLeft.abs())}',
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        Text(
                          '월 평균 ${plan.sumLeft >= 0 ? '' : '-'}${fmtKRW((plan.sumLeft / 12).round().abs())} ${plan.sumLeft >= 0 ? '남음' : '부족'}',
                          style: const TextStyle(fontSize: 11, color: Color(0xFFD1FAE5)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 4 Baseline Editable Inputs
              ResponsiveGrid(
                mobileCols: 2,
                tabletCols: 2,
                desktopCols: 4,
                children: [
                  _NumericConfigTile(
                    label: '총 월 수입 (원)',
                    value: cfg.monthlyIncome,
                    hint: '세후 실수령액 기준',
                    onSubmitted: (v) =>
                        notifier.updateConfig((c) => c.copyWith(monthlyIncome: math.max(500000, v))),
                  ),
                  _NumericConfigTile(
                    label: '월세 (원)',
                    value: cfg.monthlyRent,
                    hint: '기본 75만원 (변경 가능)',
                    onSubmitted: (v) => notifier.updateConfig((c) => c.copyWith(monthlyRent: v)),
                  ),
                  _NumericConfigTile(
                    label: '추가 고정지출 (월세 제외)',
                    value: cfg.extraFixedManual,
                    hint: '카드 감지 고정비: ${fmtKRW(plan.autoFixedSum)}',
                    hintColor: AppColors.indigoDark,
                    onSubmitted: (v) =>
                        notifier.updateConfig((c) => c.copyWith(extraFixedManual: v)),
                  ),
                  _NumericConfigTile(
                    label: '예상 월 장보기 (0=자동)',
                    value: cfg.expectedGroceryMonthly,
                    hint: '자동 반영 장보기: ${fmtKRW(plan.autoGrocery)}',
                    hintColor: AppColors.emeraldDark,
                    onSubmitted: (v) =>
                        notifier.updateConfig((c) => c.copyWith(expectedGroceryMonthly: v)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Fixed Breakdown Table + 2027 Stacked Bar Chart
              ResponsiveTwoPane(
                leftFlex: 5,
                rightFlex: 7,
                left: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text('매월 고정 지출 종류 (월세 제외)',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(width: 8),
                          Text('월 ${fmtKRW(plan.fixedExRent)}',
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.indigoDark)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (plan.fixedBreakdownRows.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            '감지된 고정지출이 없습니다. 엑셀을 올리거나 추가 고정지출을 입력해 주세요.',
                            style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                          ),
                        )
                      else
                        for (final row in plan.fixedBreakdownRows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: Text(row.category,
                                      style: const TextStyle(
                                          fontSize: 12, fontWeight: FontWeight.w700)),
                                ),
                                Expanded(
                                  flex: 5,
                                  child: Text(
                                    row.names.join(', '),
                                    style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  fmtKRW(row.total),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.indigoDark),
                                ),
                              ],
                            ),
                          ),
                      const Divider(height: 18),
                      Text(
                        '* 월세 ${fmtKRW(plan.rent)} 포함 총 고정 성격 지출: ${fmtKRW(plan.rent + plan.fixedExRent)}/월',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                right: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text('2027년 월별 예상 지출 구성 vs 월 수입',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                        Text('누적 막대(지출) · 점선(수입)',
                            style: TextStyle(fontSize: 11, color: AppColors.inkMuted)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _StackedExpenseChart(plan: plan),
                    const SizedBox(height: 8),
                    const Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _MiniLegend(color: AppColors.slate, label: '월세'),
                        _MiniLegend(color: AppColors.indigo, label: '고정지출'),
                        _MiniLegend(color: AppColors.amber, label: '남은 할부'),
                        _MiniLegend(color: AppColors.emerald, label: '예상 장보기'),
                        _MiniLegend(color: AppColors.rose, label: '마통 상환·이자'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 1월 특별 대응 선택지 A/B/C
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PillBadge(
                              text: '1월 특별 대응 · 2~12월 방어',
                              bg: Color(0xFFFDE68A),
                              fg: Color(0xFF78350F),
                            ),
                            SizedBox(height: 4),
                            Text('1월(월세 75만원 + 카드값) 마통·비상금 300만원 최적 선택지',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                          ],
                        ),
                        SizedBox(
                          width: 190,
                          child: _InlineNumberField(
                            label: '1월 카드값 (원)',
                            value: cfg.janCardOverride,
                            onSubmitted: (v) =>
                                notifier.updateConfig((c) => c.copyWith(janCardOverride: v)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ResponsiveGrid(
                      mobileCols: 1,
                      tabletCols: 3,
                      desktopCols: 3,
                      children: plan.janChoices.map((c) {
                        final isSel = c.mode == plan.activeMode;
                        return InkWell(
                          onTap: () => notifier.setJanChoiceMode(c.mode),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isSel ? Colors.white : Colors.white.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSel ? AppColors.primary : const Color(0xFFFDE68A),
                                width: isSel ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        c.title,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: isSel ? AppColors.primaryDark : AppColors.inkPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    PillBadge(
                                      text: c.badge,
                                      bg: isSel ? AppColors.primary : AppColors.surfaceMuted,
                                      fg: isSel ? Colors.white : AppColors.inkSecondary,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(c.desc,
                                    style: const TextStyle(
                                        fontSize: 11.5, color: AppColors.inkSecondary, height: 1.35)),
                                const SizedBox(height: 8),
                                Text(
                                  '1월 마통 투입: ${fmtKRW(c.janOdDraw)} · 2월~ 상환: ${fmtKRW(c.monthlyRepay)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: c.mode == 'B' ? AppColors.emeraldDark : AppColors.roseDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 1~12월 직접 수정 가능 통합 표
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Text('💡 아래 표의 1~12월 금액 칸을 탭해 직접 수정하면 지출·남는 돈·그래프가 즉시 재계산됩니다.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  OutlinedButton.icon(
                    onPressed: () => notifier.resetMonthlyOverrides(),
                    icon: const Icon(Icons.refresh, size: 15),
                    label: const Text('표 자동 계산값으로 되돌리기', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 38,
                    dataRowMinHeight: 42,
                    dataRowMaxHeight: 48,
                    columnSpacing: 12,
                    headingRowColor: WidgetStateProperty.all(AppColors.surfaceMuted),
                    columns: const [
                      DataColumn(label: Text('청구월', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                      DataColumn(numeric: true, label: Text('월세', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                      DataColumn(numeric: true, label: Text('고정지출', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                      DataColumn(numeric: true, label: Text('남은 할부', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                      DataColumn(numeric: true, label: Text('예상 장보기', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                      DataColumn(numeric: true, label: Text('마통 활용/상환', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.roseDark))),
                      DataColumn(numeric: true, label: Text('지출 합계', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                      DataColumn(numeric: true, label: Text('남는 돈', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.emeraldDark))),
                    ],
                    rows: [
                      ...plan.monthlyRows.map((r) {
                        return DataRow(
                          color: r.month == 1
                              ? WidgetStateProperty.all(AppColors.amberSoft.withValues(alpha: 0.6))
                              : null,
                          cells: [
                            DataCell(Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(r.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                if (r.month == 1) ...[
                                  const SizedBox(width: 4),
                                  const PillBadge(text: '특별', bg: Color(0xFFFDE68A), fg: Color(0xFF78350F)),
                                ],
                              ],
                            )),
                            DataCell(_EditableAmountCell(
                              value: r.rent,
                              label: '${r.label} 월세',
                              onSave: (v) => notifier.setMonthlyOverride(r.month, 'rent', v),
                            )),
                            DataCell(_EditableAmountCell(
                              value: r.fixedExRent,
                              label: '${r.label} 고정지출(월세제외)',
                              color: AppColors.indigoDark,
                              onSave: (v) => notifier.setMonthlyOverride(r.month, 'fixed', v),
                            )),
                            DataCell(_EditableAmountCell(
                              value: r.inst,
                              label: '${r.label} 남은 할부',
                              color: r.inst > 0 ? AppColors.amberDark : AppColors.emeraldDark,
                              onSave: (v) => notifier.setMonthlyOverride(r.month, 'inst', v),
                            )),
                            DataCell(_EditableAmountCell(
                              value: r.grocery,
                              label: '${r.label} 예상 장보기',
                              onSave: (v) => notifier.setMonthlyOverride(r.month, 'grocery', v),
                            )),
                            DataCell(_EditableAmountCell(
                              value: r.od,
                              label: '${r.label} ${r.month == 1 ? '마통 유입(방어)' : '마통 상환·이자'}',
                              color: r.month == 1 ? AppColors.primaryDark : AppColors.roseDark,
                              subLabel: r.month == 1 ? '유입' : '상환',
                              onSave: (v) => notifier.setMonthlyOverride(r.month, 'od', v),
                            )),
                            DataCell(Text(fmtKRW(r.totalExp),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                            DataCell(Text(
                              fmtSignedKRW(r.left),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: r.left >= 0 ? AppColors.emeraldDark : AppColors.rose,
                              ),
                            )),
                          ],
                        );
                      }),
                      DataRow(
                        color: WidgetStateProperty.all(AppColors.surfaceMuted),
                        cells: [
                          const DataCell(Text('연간 합계', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                          DataCell(Text(fmtKRW(plan.sumRent), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                          DataCell(Text(fmtKRW(plan.sumFixed), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                          DataCell(Text(fmtKRW(plan.sumInst), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                          DataCell(Text(fmtKRW(plan.sumGrocery), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                          DataCell(Text(fmtKRW(plan.sumOd),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.roseDark))),
                          DataCell(Text(fmtKRW(plan.sumExp), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                          DataCell(Text(
                            fmtSignedKRW(plan.sumLeft),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: plan.sumLeft >= 0 ? AppColors.emeraldDark : AppColors.rose,
                            ),
                          )),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ===== PART 2: 1월 카드값 & 300~400만원 (마통/여유자금) 전략 =====
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 10,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillBadge(text: '2027년 1월 카드값 & 300~400만원 활용 전략', bg: AppColors.amberSoft, fg: AppColors.amberDark),
                      SizedBox(height: 6),
                      Text('1월 총 카드값 진단 & 자금 출처별 최적 전략',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('2027년 1월 예상 총 카드값',
                            style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1))),
                        Text(fmtKRW(plan.janTotalCardBill),
                            style: const TextStyle(
                                fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFFFBBF24))),
                        Text(
                          '예상 일시불 ${fmtMan(plan.janLumpsumEst)} + 1월 할부 ${fmtMan(plan.janInst)}',
                          style: const TextStyle(fontSize: 10.5, color: Color(0xFFCBD5E1)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Windfall Amount + Source + Jan Pay Ratio
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: ResponsiveGrid(
                  mobileCols: 1,
                  tabletCols: 3,
                  desktopCols: 3,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InlineNumberField(
                          label: '생긴 금액 (원)',
                          value: wAmt,
                          onSubmitted: (v) =>
                              notifier.updateConfig((c) => c.copyWith(windfallAmount: v)),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (final preset in [3000000, 3500000, 4000000])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  child: OutlinedButton(
                                    onPressed: () => notifier
                                        .updateConfig((c) => c.copyWith(windfallAmount: preset)),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                      backgroundColor: Colors.white,
                                      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                    child: Text('${preset ~/ 10000}만'),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('자금 출처 선택',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => notifier
                                    .updateConfig((c) => c.copyWith(windfallSource: 'overdraft')),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isOverdraft ? AppColors.inkPrimary : Colors.white,
                                  foregroundColor: isOverdraft ? Colors.white : AppColors.inkPrimary,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                                child: const Text('마통·비상금'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () =>
                                    notifier.updateConfig((c) => c.copyWith(windfallSource: 'bonus')),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: !isOverdraft ? AppColors.primary : Colors.white,
                                  foregroundColor: !isOverdraft ? Colors.white : AppColors.inkPrimary,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                                child: const Text('순수 여유자금'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('마통·대출 금리 (연)', style: TextStyle(fontSize: 11)),
                            Text('${cfg.overdraftApr.toStringAsFixed(1)}%',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          ],
                        ),
                        Slider(
                          value: cfg.overdraftApr.clamp(3.5, 15.0),
                          min: 3.5,
                          max: 15.0,
                          divisions: 23,
                          activeColor: AppColors.amberDark,
                          onChanged: isOverdraft
                              ? (v) => notifier.updateConfig(
                                  (c) => c.copyWith(overdraftApr: double.parse(v.toStringAsFixed(1))))
                              : null,
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('1월 카드값 상환 투입 비중',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            Text('${cfg.janCardPayRatio}%',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryDark)),
                          ],
                        ),
                        Slider(
                          value: cfg.janCardPayRatio.toDouble().clamp(0, 100),
                          min: 0,
                          max: 100,
                          divisions: 10,
                          onChanged: (v) => notifier
                              .updateConfig((c) => c.copyWith(janCardPayRatio: v.round())),
                        ),
                        Text(
                          '1월 투입액: ${fmtKRW(plan.janPayFromWindfall)} (잔여 ${fmtKRW(math.max(0, wAmt - plan.janPayFromWindfall))})',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 1월 생활비 권장 가이드 3카드
              ResponsiveGrid(
                mobileCols: 1,
                tabletCols: 3,
                desktopCols: 3,
                children: [
                  KpiCard(
                    label: '1월 카드값 상환 후 잔여 청구액',
                    value: fmtKRW(plan.janCardRemainAfterWindfall),
                    valueColor: AppColors.primaryDark,
                    subtitle: '총 ${fmtKRW(plan.janTotalCardBill)} 중 ${fmtKRW(math.min(plan.janPayFromWindfall, plan.janTotalCardBill))} 선정리',
                    backgroundColor: AppColors.primarySoft,
                    borderColor: const Color(0xFFBFDBFE),
                  ),
                  KpiCard(
                    label: '1월 한 달 권장 생활비 (최소 ~ 최대)',
                    value: '${fmtMan(plan.minLivingJan)} ~ ${fmtMan(math.max(plan.minLivingJan, plan.maxLivingJan))}',
                    valueColor: AppColors.emeraldDark,
                    subtitle: '월세·고정지출·카드값·${isOverdraft ? '마통이자' : '이자0'} 제외 가용 범위',
                    backgroundColor: AppColors.emeraldSoft,
                    borderColor: const Color(0xFFA7F3D0),
                  ),
                  KpiCard(
                    label: isOverdraft ? '마통·비상금대출 월 예상 이자' : '여유자금 잔여분 예치 수익',
                    value:
                        '${isOverdraft ? '-' : '+'}${fmtKRW(isOverdraft ? plan.overdraftMonthlyInt : (math.max(0, wAmt - plan.janPayFromWindfall) * 0.032 / 12).round())}/월',
                    valueColor: isOverdraft ? AppColors.rose : AppColors.emeraldDark,
                    subtitle: isOverdraft
                        ? '연 ${cfg.overdraftApr.toStringAsFixed(1)}% 기준 (${fmtKRW(wAmt)} 사용 가정)'
                        : '연 3.2% 파킹통장 기준',
                    backgroundColor: AppColors.surfaceMuted,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 3 Strategy Cards
              ResponsiveGrid(
                mobileCols: 1,
                tabletCols: 3,
                desktopCols: 3,
                children: [
                  _StrategyCard(
                    title: isOverdraft ? '전략 A · 리볼빙·고금리 대환형' : '전략 A · 고금리 부채 우선 청산형',
                    subtitle: '리볼빙 전액 → 잔여 할부 선결제 → 나머지 보관',
                    badge: '추천 1순위',
                    highlight: true,
                    rows: [
                      ('1) 리볼빙 상환', fmtKRW(plan.revPayA)),
                      ('2) 할부 선결제', fmtKRW(plan.instPayA)),
                      ('3) 비상금 보관', fmtKRW(plan.saveA)),
                    ],
                    netGain: plan.netGainA,
                  ),
                  _StrategyCard(
                    title: '전략 B · 1월 카드값 완충 + 비상금형',
                    subtitle: '리볼빙과 1월 청구액 방어 후 나머지는 파킹 보관',
                    rows: [
                      ('1) 리볼빙 상환', fmtKRW(plan.revPayB)),
                      ('2) 1월 카드값 지원', fmtKRW(plan.janCardHelpB)),
                      ('3) 파킹통장 비상금', fmtKRW(plan.emergencyB)),
                    ],
                    netGain: plan.netGainB,
                  ),
                  _StrategyCard(
                    title: '전략 C · 단순 보유/예치 (비추천)',
                    subtitle: '카드 부채를 그대로 둔 채 계좌에만 넣는 경우',
                    rows: [
                      ('1) 파킹 이자(3.2%)', '+${fmtKRW((wAmt * 0.032).round())}'),
                      (
                        '2) 리볼빙·마통 이자',
                        '-${fmtKRW((math.min(wAmt, d.revolvingTotal) * (cfg.revolvingApr / 100)).round() + plan.overdraftCostYear)}'
                      ),
                      ('3) 월 고정 부담 감소', '없음'),
                    ],
                    netGain: plan.netGainC,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ===== PART 3: 2027년 2~12월 저축 가능액 예측 & 누적 목돈 =====
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 10,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillBadge(text: '2027년 2월 ~ 12월 저축 로드맵'),
                      SizedBox(height: 6),
                      Text('고정비 + 남은 할부 근거 2~12월 매달 저축 가능액',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('2027년 12월 누적 저축액 (2~12월)',
                            style: TextStyle(fontSize: 11, color: Color(0xFFDBEAFE))),
                        Text(fmtKRW(plan.savings2027Final),
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                        Text('2~12월 월 평균 저축 ${fmtKRW(plan.avgFebDec)}',
                            style: const TextStyle(fontSize: 11, color: Color(0xFFDBEAFE))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ResponsiveGrid(
                mobileCols: 1,
                tabletCols: 2,
                desktopCols: 2,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('월 최소 저축 목표',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            Text(fmtMan(cfg.targetSavings),
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary)),
                          ],
                        ),
                        Slider(
                          value: cfg.targetSavings.toDouble().clamp(300000, 2000000),
                          min: 300000,
                          max: 2000000,
                          divisions: 34,
                          onChanged: (v) => notifier
                              .updateConfig((c) => c.copyWith(targetSavings: (v / 50000).round() * 50000)),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('추가 변동비(일시불) 절감률',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            Text('${cfg.extraTrimPct}%',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.emeraldDark)),
                          ],
                        ),
                        Slider(
                          value: cfg.extraTrimPct.toDouble().clamp(0, 40),
                          min: 0,
                          max: 40,
                          divisions: 8,
                          activeColor: AppColors.emerald,
                          onChanged: (v) => notifier
                              .updateConfig((c) => c.copyWith(extraTrimPct: v.round())),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ResponsiveTwoPane(
                leftFlex: 7,
                rightFlex: 5,
                left: _CumulativeSavingsChart(rows: plan.febDecRows, target: cfg.targetSavings),
                right: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('목표(월 ${fmtMan(cfg.targetSavings)}) 달성 요약',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          _SimpleRow('2월 저축 가능액', fmtKRW(plan.febDecRows.first.save)),
                          _SimpleRow('12월 저축 가능액 (할부 축소)', fmtKRW(plan.febDecRows.last.save),
                              valueColor: AppColors.primary),
                          _SimpleRow('월세+고정+장보기 합계',
                              '${fmtKRW(plan.rent + plan.fixedExRent + plan.expectedGrocery)}/월'),
                          const Divider(height: 16),
                          Text(
                            plan.gapToTarget == 0
                                ? '2~12월 평균 저축(${fmtKRW(plan.avgFebDec)})이 목표(${fmtMan(cfg.targetSavings)})를 달성해 12월 말 ${fmtKRW(plan.savings2027Final)}이 모입니다.'
                                : '목표(${fmtMan(cfg.targetSavings)}) 달성을 위해 월 평균 ${fmtKRW(plan.gapToTarget)} 추가 절약이 필요합니다.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: plan.gapToTarget == 0 ? AppColors.emeraldDark : AppColors.amberDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            color: AppColors.surfaceMuted,
                            child: const Row(
                              children: [
                                Expanded(child: Text('월', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                                Expanded(
                                    child: Text('월 저축 가능액',
                                        textAlign: TextAlign.right,
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                                Expanded(
                                    child: Text('누적 목돈',
                                        textAlign: TextAlign.right,
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              ],
                            ),
                          ),
                          for (final r in plan.febDecRows)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: const BoxDecoration(
                                border: Border(top: BorderSide(color: AppColors.border)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Text('${r.month}월', style: const TextStyle(fontSize: 12))),
                                  Expanded(
                                    child: Text(
                                      fmtKRW(r.save),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: r.save >= cfg.targetSavings
                                            ? AppColors.emeraldDark
                                            : AppColors.inkPrimary,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      fmtKRW(r.cum),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StackedExpenseChart extends StatelessWidget {
  const _StackedExpenseChart({required this.plan});
  final SavingsPlanResult plan;

  @override
  Widget build(BuildContext context) {
    final maxRow = plan.monthlyRows.fold<int>(
      plan.income,
      (m, r) => math.max(m, r.rent + r.fixedExRent + r.inst + r.grocery + r.odExpense),
    );
    final maxY = math.max(1000000.0, maxRow * 1.18);

    return SizedBox(
      height: 230,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              HorizontalLine(
                y: plan.income.toDouble(),
                color: AppColors.inkPrimary,
                strokeWidth: 2,
                dashArray: [6, 4],
                label: HorizontalLineLabel(
                  show: true,
                  alignment: Alignment.topRight,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.inkPrimary,
                  ),
                  labelResolver: (_) => '월 수입 ${fmtMan(plan.income)}',
                ),
              ),
            ],
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (v, _) => Text(
                  fmtShortMan(v),
                  style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, _) => Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text('${v.round() + 1}월',
                      style: const TextStyle(fontSize: 10, color: AppColors.inkSecondary)),
                ),
              ),
            ),
          ),
          barGroups: List.generate(plan.monthlyRows.length, (i) {
            final r = plan.monthlyRows[i];
            final s1 = r.rent.toDouble();
            final s2 = s1 + r.fixedExRent;
            final s3 = s2 + r.inst;
            final s4 = s3 + r.grocery;
            final s5 = s4 + r.odExpense;
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: s5,
                  width: 15,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  rodStackItems: [
                    BarChartRodStackItem(0, s1, AppColors.slate),
                    BarChartRodStackItem(s1, s2, AppColors.indigo),
                    BarChartRodStackItem(s2, s3, AppColors.amber),
                    BarChartRodStackItem(s3, s4, AppColors.emerald),
                    BarChartRodStackItem(s4, s5, AppColors.rose),
                  ],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _CumulativeSavingsChart extends StatelessWidget {
  const _CumulativeSavingsChart({required this.rows, required this.target});
  final List<FebDecSavingRow> rows;
  final int target;

  @override
  Widget build(BuildContext context) {
    final maxVal = math.max(
      rows.isEmpty ? 1000000 : rows.last.cum,
      target * 11,
    );
    final maxY = math.max(500000.0, maxVal * 1.15);

    return SizedBox(
      height: 260,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 48,
                getTitlesWidget: (v, _) => Text(
                  fmtShortMan(v),
                  style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                getTitlesWidget: (v, _) {
                  final idx = v.round();
                  if (idx < 0 || idx >= rows.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text('${rows[idx].month}월',
                        style: const TextStyle(fontSize: 10, color: AppColors.inkSecondary)),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var i = 0; i < rows.length; i++)
                  FlSpot(i.toDouble(), rows[i].cum.toDouble()),
              ],
              isCurved: true,
              color: AppColors.primary,
              barWidth: 3,
              belowBarData: BarAreaData(
                show: true,
                color: AppColors.primary.withValues(alpha: 0.12),
              ),
            ),
            LineChartBarData(
              spots: [
                for (var i = 0; i < rows.length; i++)
                  FlSpot(i.toDouble(), (target * (i + 1)).toDouble()),
              ],
              isCurved: false,
              color: AppColors.emerald,
              barWidth: 2,
              dashArray: [6, 4],
              dotData: const FlDotData(show: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumericConfigTile extends StatefulWidget {
  const _NumericConfigTile({
    required this.label,
    required this.value,
    required this.hint,
    this.hintColor = AppColors.inkMuted,
    required this.onSubmitted,
  });

  final String label;
  final int value;
  final String hint;
  final Color hintColor;
  final ValueChanged<int> onSubmitted;

  @override
  State<_NumericConfigTile> createState() => _NumericConfigTileState();
}

class _NumericConfigTileState extends State<_NumericConfigTile> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(covariant _NumericConfigTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _ctrl.text != widget.value.toString()) {
      _ctrl.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            onChanged: (txt) {
              final parsed = int.tryParse(txt.replaceAll(',', '').trim());
              if (parsed != null && parsed >= 0) {
                widget.onSubmitted(parsed);
              }
            },
          ),
          const SizedBox(height: 4),
          Text(widget.hint, style: TextStyle(fontSize: 10.5, color: widget.hintColor)),
        ],
      ),
    );
  }
}

class _InlineNumberField extends StatefulWidget {
  const _InlineNumberField({
    required this.label,
    required this.value,
    required this.onSubmitted,
  });

  final String label;
  final int value;
  final ValueChanged<int> onSubmitted;

  @override
  State<_InlineNumberField> createState() => _InlineNumberFieldState();
}

class _InlineNumberFieldState extends State<_InlineNumberField> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(covariant _InlineNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _ctrl.text != widget.value.toString()) {
      _ctrl.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: widget.label),
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
      onChanged: (txt) {
        final v = int.tryParse(txt.replaceAll(',', '').trim());
        if (v != null && v >= 0) widget.onSubmitted(v);
      },
    );
  }
}

class _EditableAmountCell extends StatelessWidget {
  const _EditableAmountCell({
    required this.value,
    required this.label,
    required this.onSave,
    this.color = AppColors.inkPrimary,
    this.subLabel,
  });

  final int value;
  final String label;
  final ValueChanged<int> onSave;
  final Color color;
  final String? subLabel;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final ctrl = TextEditingController(text: value.toString());
        final updated = await showDialog<int>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('$label 수정', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '금액 (원)'),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
              FilledButton(
                onPressed: () {
                  final parsed = int.tryParse(ctrl.text.replaceAll(',', '').trim()) ?? value;
                  Navigator.pop(ctx, math.max(0, parsed));
                },
                child: const Text('적용'),
              ),
            ],
          ),
        );
        if (updated != null) onSave(updated);
      },
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              fmtKRW(value),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
                decoration: TextDecoration.underline,
                decorationStyle: TextDecorationStyle.dotted,
              ),
            ),
            if (subLabel != null)
              Text(subLabel!, style: TextStyle(fontSize: 9.5, color: color)),
          ],
        ),
      ),
    );
  }
}

class _StrategyCard extends StatelessWidget {
  const _StrategyCard({
    required this.title,
    required this.subtitle,
    required this.rows,
    required this.netGain,
    this.badge,
    this.highlight = false,
  });

  final String title;
  final String subtitle;
  final List<(String, String)> rows;
  final int netGain;
  final String? badge;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight ? AppColors.primarySoft.withValues(alpha: 0.55) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight ? AppColors.primary : AppColors.border,
          width: highlight ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) ...[
            PillBadge(text: badge!, bg: AppColors.primary, fg: Colors.white),
            const SizedBox(height: 6),
          ],
          Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
          const SizedBox(height: 10),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(r.$1,
                        style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary),
                        overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 8),
                  Text(r.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text('연간 순금융 효과', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Text(
                fmtSignedKRW(netGain),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: netGain >= 0 ? AppColors.primaryDark : AppColors.rose,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniLegend extends StatelessWidget {
  const _MiniLegend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.inkSecondary)),
      ],
    );
  }
}

class _SimpleRow extends StatelessWidget {
  const _SimpleRow(this.label, this.value, {this.valueColor = AppColors.inkPrimary});
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label,
                style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary),
                overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: valueColor)),
        ],
      ),
    );
  }
}

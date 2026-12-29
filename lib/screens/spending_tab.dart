import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/analytics_provider.dart';
import '../providers/app_state_provider.dart';
import '../widgets/common_cards.dart';

class SpendingTab extends ConsumerWidget {
  const SpendingTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(cardFlowProvider);
    final cfg = appState.config;
    final d = ref.watch(analyticsSummaryProvider);

    final totalBillDenom = math.max(1, d.totalBillDec);
    final gCount = d.groceryTxs.length;
    final gAvg = gCount > 0 ? (d.groceryTotal / gCount).round() : 0;
    final totalFood = math.max(1, d.groceryTotal + d.diningTotal);
    final freqMsg = gCount >= 4
        ? '월 $gCount회(주 1회 이상) 장을 보고 있어 소액 충동구매가 섞이기 쉬운 패턴입니다. 주 1회 쇼핑 리스트 기반으로 묶어 결제하면 식재료 폐기와 중복 구매를 크게 줄일 수 있습니다.'
        : '장보기 횟수($gCount회)는 적정하나, 건당 금액(${fmtKRW(gAvg)})이 크므로 대형마트·온라인몰 10% 청구할인 카드와 묶어 쓰면 체감 절감 효과가 큽니다.';

    final catEntries = d.catTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final sumCat = math.max(1, catEntries.fold<int>(0, (s, e) => s + e.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Brand Summary Cards (쿠팡, 배민, 컬리, 외식, 넥슨)
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillBadge(text: '브랜드·종류별 요약'),
                      SizedBox(height: 6),
                      Text('주요 이용처 대략적 지출 (쿠팡 · 배민 · 컬리 · 외식 · 넥슨)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      Text('업로드된 카드 내역에서 가맹점 키워드를 자동 인식해 대략적인 금액과 비중을 집계합니다.',
                          style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                    ],
                  ),
                  PillBadge(
                    text: '주요 항목 합계 약 ${fmtKRW(d.brandGrandTotal)}',
                    bg: AppColors.surfaceMuted,
                    fg: AppColors.inkPrimary,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ResponsiveGrid(
                mobileCols: 2,
                tabletCols: 3,
                desktopCols: 5,
                children: d.brandStats.map((st) {
                  final pct = ((st.sum / totalBillDenom) * 100).round();
                  final approx = st.sum > 0 ? '약 ${fmtMan(st.sum)}' : '0원';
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(st.label,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            PillBadge(
                              text: '${st.count}건',
                              bg: Colors.white,
                              fg: AppColors.inkSecondary,
                              borderColor: AppColors.border,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(approx,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text('${fmtKRW(st.sum)} · $pct%',
                            style: const TextStyle(fontSize: 11, color: AppColors.inkMuted)),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Grocery Optimization Simulator
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 10,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillBadge(text: '맞춤 절약 가이드 1-2', bg: AppColors.emeraldSoft, fg: AppColors.emeraldDark),
                      SizedBox(height: 6),
                      Text('장보기 · 식비 경제적 활용 분석 & 절감 시뮬레이터',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      Text('대형마트·슈퍼·식자재(장보기)와 편의점·배달 지출 패턴을 함께 분석합니다.',
                          style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('장보기 최적화 시 2027년 추가 목돈',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.emeraldDark)),
                        Text('+${fmtKRW(d.groceryMonthlySave * 12)}',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.emeraldDark)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ResponsiveTwoPane(
                leftFlex: 5,
                rightFlex: 7,
                left: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: KpiCard(
                            label: '월 장보기(마트) 지출',
                            value: fmtKRW(d.groceryTotal),
                            subtitle: '$gCount회 · 회당 ${fmtKRW(gAvg)}',
                            backgroundColor: AppColors.surfaceMuted,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: KpiCard(
                            label: '외식 · 배달 · 편의점',
                            value: fmtKRW(d.diningTotal),
                            valueColor: AppColors.amberDark,
                            subtitle: '식비 총액의 ${((d.diningTotal / totalFood) * 100).round()}%',
                            backgroundColor: AppColors.surfaceMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('장보기 패턴 진단',
                              style: TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                          const SizedBox(height: 6),
                          Text(freqMsg, style: const TextStyle(fontSize: 12, height: 1.45)),
                          const SizedBox(height: 6),
                          Text(
                            '현재 체크된 전략을 실천하면 매달 ${fmtKRW(d.groceryMonthlySave)}, 2027년 12월까지 총 ${fmtKRW(d.groceryMonthlySave * 12)}의 목돈을 추가로 확보할 수 있습니다.',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                right: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('실천할 장보기 절약 전략을 체크해 보세요 (2027 목돈 플래너에 자동 반영)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    _SavingCheckTile(
                      checked: cfg.groceryCheckWeekly,
                      title: '주 1회 리스트 장보기 + 냉장고 파먹기 (충동구매 15% 절감)',
                      subtitle: '소액 잦은 마트·편의점 방문 대신 주간 식단표 기준으로 한 번에 구매',
                      savingText: '+${fmtKRW(d.saveWeekly)}/월',
                      onChanged: (v) => ref
                          .read(cardFlowProvider.notifier)
                          .updateConfig((c) => c.copyWith(groceryCheckWeekly: v)),
                    ),
                    const SizedBox(height: 8),
                    _SavingCheckTile(
                      checked: cfg.groceryCheckDelivery,
                      title: '배달·편의점 지출의 30%를 집밥·밀키트 장보기로 전환',
                      subtitle: '배달비·높은 단가 대신 마트 반조리·대용량 식재료로 대체 시 순절감 효과',
                      savingText: '+${fmtKRW(d.saveDelivery)}/월',
                      onChanged: (v) => ref
                          .read(cardFlowProvider.notifier)
                          .updateConfig((c) => c.copyWith(groceryCheckDelivery: v)),
                    ),
                    const SizedBox(height: 8),
                    _SavingCheckTile(
                      checked: cfg.groceryCheckCard,
                      title: '주말 대형마트·장보기 10% 할인 카드 집중 결제',
                      subtitle: '신한 Mr.Life(주말 마트 10%), 알파벳카드S(마트·슈퍼 10%) 등 활용 (월 한도 2만원 가정)',
                      savingText: '+${fmtKRW(d.saveMartCard)}/월',
                      onChanged: (v) => ref
                          .read(cardFlowProvider.notifier)
                          .updateConfig((c) => c.copyWith(groceryCheckCard: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Recurring Cut Simulator & Category Breakdown
        ResponsiveTwoPane(
          leftFlex: 7,
          rightFlex: 5,
          left: SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PillBadge(text: '정기 소비 분석 1-3', bg: AppColors.indigoSoft, fg: AppColors.indigoDark),
                          SizedBox(height: 4),
                          Text('매달 빠져나가는 정기 지출 · 구독 목록',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                          Text('줄이거나 해지할 항목을 체크하면 2027년 목돈 목표에 즉시 반영됩니다.',
                              style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('월 정기 지출 합계',
                            style: TextStyle(fontSize: 11, color: AppColors.inkMuted)),
                        Text(fmtKRW(d.recurringTotal),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.indigoDark)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (d.recurringItems.isEmpty)
                  const Text('감지된 정기 지출 항목이 없습니다.',
                      style: TextStyle(fontSize: 12, color: AppColors.inkMuted))
                else
                  for (final item in d.recurringItems) ...[
                    Builder(builder: (_) {
                      final cut = cfg.cutRecurringIds.contains(item.id);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: cut ? AppColors.emeraldSoft : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: cut ? const Color(0xFF6EE7B7) : AppColors.border,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: CheckboxListTile(
                            value: cut,
                            dense: true,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: AppColors.emerald,
                            title: Text(
                              item.merchant,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                decoration: cut ? TextDecoration.lineThrough : null,
                                color: cut ? AppColors.inkMuted : AppColors.inkPrimary,
                              ),
                            ),
                            subtitle: Text('${item.category} · ${item.cardName}',
                                style: const TextStyle(fontSize: 11)),
                            secondary: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${fmtKRW(item.amount)}/월',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: cut ? AppColors.emeraldDark : AppColors.inkPrimary,
                                    )),
                                Text('연 ${fmtKRW(item.amount * 12)}',
                                    style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted)),
                              ],
                            ),
                            onChanged: (_) =>
                                ref.read(cardFlowProvider.notifier).toggleCutRecurring(item.id),
                          ),
                        ),
                      );
                    }),
                  ],
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text('체크한 정기지출 정리 시 절감액',
                          style: TextStyle(fontSize: 12, color: AppColors.inkSecondary)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '월 ${fmtKRW(d.recurringCutMonthly)} (연 ${fmtKRW(d.recurringCutMonthly * 12)})',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.emeraldDark),
                    ),
                  ],
                ),
              ],
            ),
          ),
          right: SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('카테고리별 지출 비중 상세',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const Text('일시불 + 당월 할부 기준 소비 구조',
                    style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                const SizedBox(height: 14),
                if (catEntries.isEmpty)
                  const Text('표시할 카테고리 데이터가 없습니다.',
                      style: TextStyle(fontSize: 12, color: AppColors.inkMuted))
                else
                  for (final entry in catEntries) ...[
                    Builder(builder: (_) {
                      final pct = (entry.value / sumCat).clamp(0.0, 1.0);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(entry.key,
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w600)),
                                Text('${fmtKRW(entry.value)} (${(pct * 100).round()}%)',
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w800)),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 7,
                                backgroundColor: const Color(0xFFF1F5F9),
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SavingCheckTile extends StatelessWidget {
  const _SavingCheckTile({
    required this.checked,
    required this.title,
    required this.subtitle,
    required this.savingText,
    required this.onChanged,
  });

  final bool checked;
  final String title;
  final String subtitle;
  final String savingText;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: checked ? const Color(0xFF6EE7B7) : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: CheckboxListTile(
        value: checked,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: AppColors.emerald,
        title: Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.inkMuted)),
        secondary: Text(
          savingText,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.emeraldDark,
          ),
        ),
        onChanged: (v) => onChanged(v ?? false),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/analytics_provider.dart';
import '../providers/app_state_provider.dart';
import '../widgets/common_cards.dart';

class InstallmentTab extends ConsumerWidget {
  const InstallmentTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(cardFlowProvider);
    final d = ref.watch(analyticsSummaryProvider);

    final freeLabel = d.lastActiveMonth == 0
        ? '남은 할부 없음 (2027년 1월부터 0원)'
        : d.lastActiveMonth < 12
            ? '2027년 ${d.lastActiveMonth + 1}월부터 할부 0원 달성'
            : '2027년 12월 이후에도 잔여 할부 존재';

    final maxY = math.max(
      500000.0,
      d.monthly2027Inst.fold<int>(0, (m, e) => math.max(m, e.amount)) * 1.18,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Dark Hero Banner
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF172554)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              final left = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '2026년 12월 기준 시뮬레이션',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFDBEAFE)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '앞으로 새 할부를 쓰지 않는다면, 2027년 매달 얼마씩 나올까요?',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '현재 남은 할부 회차를 2027년 1월~12월 월별로 자동 배치해 할부 종료 시점과 매월 줄어드는 부담을 계산합니다.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1)),
                  ),
                ],
              );

              final right = Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('2027년 연간 잔여 할부 총액',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFFBFDBFE))),
                    const SizedBox(height: 4),
                    Text(
                      fmtKRW(d.inst2027Total),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      freeLabel,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6EE7B7),
                      ),
                    ),
                  ],
                ),
              );

              if (c.maxWidth < 720) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [left, const SizedBox(height: 14), right],
                );
              }
              return Row(
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 20),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 220),
                    child: right,
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // 2027 Monthly Installment Bar Chart
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('2027년 1월 ~ 12월 월별 잔여 할부 청구액 추이',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      Text('추가 할부 결제 0원 가정 · 할부가 끝날수록 매달 남는 현금이 커집니다',
                          style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      PillBadge(
                        text: '1월 할부: ${fmtKRW(d.monthly2027Inst[0].amount)}',
                        bg: AppColors.primarySoft,
                        fg: AppColors.primaryDark,
                      ),
                      PillBadge(
                        text: '12월 할부: ${fmtKRW(d.monthly2027Inst[11].amount)}',
                        bg: AppColors.emeraldSoft,
                        fg: AppColors.emeraldDark,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 240,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    gridData: const FlGridData(show: true, drawVerticalLine: false),
                    borderData: FlBorderData(show: false),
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
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${v.round() + 1}월',
                              style: const TextStyle(fontSize: 10.5, color: AppColors.inkSecondary),
                            ),
                          ),
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < 12; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: d.monthly2027Inst[i].amount.toDouble(),
                              color: d.monthly2027Inst[i].amount == 0
                                  ? AppColors.emerald
                                  : AppColors.amber,
                              width: 18,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            ),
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

        // Monthly Schedule Table + Revolving Analyzer
        ResponsiveTwoPane(
          leftFlex: 7,
          rightFlex: 5,
          left: SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('2027년 월별 할부 명세서 예측표',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const Text('2026.12 대비 절감 여유분 및 항목별 종류 배지(넥슨·쿠팡·배민·컬리·외식)',
                    style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 36,
                    dataRowMinHeight: 40,
                    dataRowMaxHeight: 54,
                    columnSpacing: 16,
                    columns: const [
                      DataColumn(label: Text('청구월', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                      DataColumn(numeric: true, label: Text('예상 할부액', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                      DataColumn(numeric: true, label: Text('2026.12 대비 절감', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                      DataColumn(label: Text('종류별 · 종료 항목', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    ],
                    rows: d.monthly2027Inst.map((m) {
                      return DataRow(
                        color: m.amount == 0
                            ? WidgetStateProperty.all(AppColors.emeraldSoft.withValues(alpha: 0.5))
                            : null,
                        cells: [
                          DataCell(Text(m.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                          DataCell(Text(
                            fmtKRW(m.amount),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: m.amount == 0 ? AppColors.emeraldDark : AppColors.inkPrimary,
                            ),
                          )),
                          DataCell(Text(
                            m.savedVsDec > 0 ? '+${fmtKRW(m.savedVsDec)}' : '-',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emeraldDark,
                            ),
                          )),
                          DataCell(
                            m.amount == 0
                                ? const Text('할부 없음',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.emeraldDark))
                                : Wrap(
                                    spacing: 4,
                                    runSpacing: 4,
                                    children: [
                                      for (final tag in m.activeBrandTags) BrandBadge(brand: tag),
                                      for (final end in m.endingNames)
                                        PillBadge(
                                          text: '$end 종료',
                                          bg: AppColors.amberSoft,
                                          fg: AppColors.amberDark,
                                        ),
                                    ],
                                  ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          right: SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Expanded(
                      child: Text('일시불 · 리볼빙 월별 부담 진단',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    ),
                    PillBadge(text: '고금리 주의', bg: AppColors.roseSoft, fg: AppColors.roseDark),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '리볼빙은 연 15~19.9%대 높은 이자가 붙어 목돈 모으기를 방해합니다.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      _KeyValRow('당월 일시불 합계', fmtKRW(d.lumpsum)),
                      const SizedBox(height: 6),
                      _KeyValRow('현재 리볼빙 이월 잔액', fmtKRW(d.revolvingTotal), valueColor: AppColors.rose),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('추정 리볼빙 금리 (연)',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          Text('${appState.config.revolvingApr.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.rose)),
                        ],
                      ),
                      Slider(
                        value: appState.config.revolvingApr.clamp(12.0, 19.9),
                        min: 12.0,
                        max: 19.9,
                        divisions: 79,
                        activeColor: AppColors.rose,
                        onChanged: (v) {
                          ref
                              .read(cardFlowProvider.notifier)
                              .updateConfig((c) => c.copyWith(revolvingApr: double.parse(v.toStringAsFixed(1))));
                        },
                      ),
                      _KeyValRow('추정 월 리볼빙 이자', fmtKRW(d.monthlyRevInterest), valueColor: AppColors.rose),
                      const SizedBox(height: 6),
                      _KeyValRow('1년 유지 시 추정 이자 손실', fmtKRW(d.monthlyRevInterest * 12),
                          valueColor: AppColors.roseDark),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text('진행 중인 할부 목록',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (d.installments.isEmpty)
                  const Text('현재 진행 중인 할부 내역이 없습니다.',
                      style: TextStyle(fontSize: 12, color: AppColors.inkMuted))
                else
                  for (final inst in d.installments)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppColors.amberSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(inst.tx.merchant,
                                          style: const TextStyle(
                                              fontSize: 12.5, fontWeight: FontWeight.w700),
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    const SizedBox(width: 6),
                                    BrandBadge(brand: inst.tx.brandTag),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${inst.tx.cardName} · ${inst.currM}/${inst.totalM}회차 (남은 ${inst.remMonths}개월)',
                                  style: const TextStyle(fontSize: 11, color: AppColors.inkSecondary),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('월 ${fmtKRW(inst.tx.amount)}',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.amberDark)),
                              Text('잔액 ${fmtKRW(inst.remAmount)}',
                                  style: const TextStyle(fontSize: 11, color: AppColors.inkMuted)),
                            ],
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _KeyValRow extends StatelessWidget {
  const _KeyValRow(this.label, this.value, {this.valueColor = AppColors.inkPrimary});
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.inkSecondary),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: valueColor)),
      ],
    );
  }
}

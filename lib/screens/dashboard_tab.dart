import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/analytics_summary.dart';
import '../models/card_transaction.dart';
import '../providers/analytics_provider.dart';
import '../providers/app_state_provider.dart';
import '../widgets/common_cards.dart';

class DashboardTab extends ConsumerStatefulWidget {
  const DashboardTab({super.key});

  @override
  ConsumerState<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends ConsumerState<DashboardTab> {
  String _payFilter = 'all';
  String _catFilter = 'all';
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(cardFlowProvider);
    final d = ref.watch(analyticsSummaryProvider);
    final income = math.max(1, appState.config.monthlyIncome);
    final billDenom = math.max(1, d.totalBillDec);

    final uniqueCats = appState.transactions.map((t) => t.category).toSet().toList();
    if (_catFilter != 'all' && !uniqueCats.contains(_catFilter)) {
      _catFilter = 'all';
    }

    final filtered = appState.transactions.where((tx) {
      if (_payFilter != 'all' && tx.payType != _payFilter) return false;
      if (_catFilter != 'all' && tx.category != _catFilter) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        if (!tx.merchant.toLowerCase().contains(q) &&
            !tx.cardName.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 4 KPI Cards
        ResponsiveGrid(
          mobileCols: 2,
          tabletCols: 2,
          desktopCols: 4,
          children: [
            KpiCard(
              label: '2026년 12월 총 청구 예정',
              badgeText: '전체',
              value: fmtKRW(d.totalBillDec),
              subtitle: '월 수입(${fmtMan(income)}) 대비 ${((d.totalBillDec / income) * 100).round()}%',
            ),
            KpiCard(
              label: '당월 일시불',
              badgeText: '일시불',
              badgeBg: AppColors.primarySoft,
              badgeFg: AppColors.primaryDark,
              value: fmtKRW(d.lumpsum),
              valueColor: AppColors.primary,
              subtitle: '당월 청구액의 ${((d.lumpsum / billDenom) * 100).round()}%',
            ),
            KpiCard(
              label: '당월 할부 청구액',
              badgeText: '할부',
              badgeBg: AppColors.amberSoft,
              badgeFg: AppColors.amberDark,
              value: fmtKRW(d.instCurrentMonth),
              valueColor: AppColors.amberDark,
              subtitle: '2027년 잔여 원금 ${fmtKRW(d.instRemainingTotal)}',
            ),
            KpiCard(
              label: '리볼빙 이월 잔액',
              badgeText: '주의',
              badgeBg: AppColors.roseSoft,
              badgeFg: AppColors.roseDark,
              value: fmtKRW(d.revolvingTotal),
              valueColor: AppColors.rose,
              subtitle: d.revolvingTotal > 0
                  ? '추정 월 이자 약 ${fmtKRW(d.monthlyRevInterest)} (연 ${appState.config.revolvingApr.toStringAsFixed(1)}%)'
                  : '리볼빙 잔액 없음 (안전)',
              subtitleColor: d.revolvingTotal > 0 ? AppColors.rose : AppColors.emeraldDark,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Charts Row
        ResponsiveTwoPane(
          leftFlex: 5,
          rightFlex: 7,
          left: _buildPaymentTypeChartCard(d),
          right: _buildCategoryBarChartCard(d),
        ),
        const SizedBox(height: 16),

        // Card Performance + Top 5 Merchants
        ResponsiveTwoPane(
          leftFlex: 7,
          rightFlex: 5,
          left: _buildCardPerformanceCard(d),
          right: _buildTopMerchantsCard(d),
        ),
        const SizedBox(height: 16),

        // Transaction Table
        _buildTransactionTableCard(filtered, uniqueCats),
      ],
    );
  }

  Widget _buildPaymentTypeChartCard(AnalyticsSummary d) {
    final total = d.lumpsum + d.instCurrentMonth + d.revolvingTotal;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('결제 유형별 비중', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text('일시불 · 당월 할부 · 리볼빙 이월',
                        style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                  ],
                ),
              ),
              PillBadge(text: '토스 스타일', bg: AppColors.surfaceMuted, fg: AppColors.inkSecondary),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 210,
            child: total <= 0
                ? const Center(
                    child: Text('데이터를 올리면 결제 비중 차트가 표시됩니다.',
                        style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
                  )
                : PieChart(
                    PieChartData(
                      centerSpaceRadius: 52,
                      sectionsSpace: 2,
                      sections: [
                        if (d.lumpsum > 0)
                          PieChartSectionData(
                            value: d.lumpsum.toDouble(),
                            color: AppColors.primary,
                            title: '${((d.lumpsum / total) * 100).round()}%',
                            radius: 42,
                            titleStyle: const TextStyle(
                                color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        if (d.instCurrentMonth > 0)
                          PieChartSectionData(
                            value: d.instCurrentMonth.toDouble(),
                            color: AppColors.amber,
                            title: '${((d.instCurrentMonth / total) * 100).round()}%',
                            radius: 42,
                            titleStyle: const TextStyle(
                                color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        if (d.revolvingTotal > 0)
                          PieChartSectionData(
                            value: d.revolvingTotal.toDouble(),
                            color: AppColors.rose,
                            title: '${((d.revolvingTotal / total) * 100).round()}%',
                            radius: 42,
                            titleStyle: const TextStyle(
                                color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _LegendDot(color: AppColors.primary, label: '일시불 (${fmtMan(d.lumpsum)})'),
              _LegendDot(color: AppColors.amber, label: '당월 할부 (${fmtMan(d.instCurrentMonth)})'),
              _LegendDot(color: AppColors.rose, label: '리볼빙 (${fmtMan(d.revolvingTotal)})'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBarChartCard(AnalyticsSummary d) {
    final entries = d.catTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final topLabel = entries.isNotEmpty
        ? '최다 지출: ${entries.first.key} (${fmtMan(entries.first.value)})'
        : '최다 지출: -';
    final maxY = entries.isEmpty
        ? 500000.0
        : math.max(500000.0, entries.first.value * 1.18);

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('지출 카테고리별 소비 통계',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text('뱅크샐러드 스타일 자동 분류 집계',
                        style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                  ],
                ),
              ),
              PillBadge(
                text: topLabel,
                bg: AppColors.emeraldSoft,
                fg: AppColors.emeraldDark,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 230,
            child: entries.isEmpty
                ? const Center(
                    child: Text('카테고리 지출 데이터가 없습니다.',
                        style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
                  )
                : BarChart(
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
                            reservedSize: 34,
                            getTitlesWidget: (v, _) {
                              final idx = v.round();
                              if (idx < 0 || idx >= entries.length) return const SizedBox.shrink();
                              final short = entries[idx].key.split('/').first;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  short,
                                  style: const TextStyle(fontSize: 10, color: AppColors.inkSecondary),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < entries.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: entries[i].value.toDouble(),
                                color: AppColors.primary,
                                width: entries.length > 6 ? 16 : 24,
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
    );
  }

  Widget _buildCardPerformanceCard(AnalyticsSummary d) {
    final entries = d.cardTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('보유 카드별 전월 실적 현황',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          const Text('더쎈카드 스타일 — 카드별 목표 실적(기본 30~50만원) 달성률',
              style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const Text('표시할 카드 이용내역이 없습니다.',
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted))
          else
            for (final entry in entries) ...[
              Builder(builder: (_) {
                final amt = entry.value;
                final target = amt >= 500000 ? 500000 : 300000;
                final pct = (amt / target).clamp(0.0, 1.0);
                final remain = math.max(0, target - amt);
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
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
                        children: [
                          Expanded(
                            child: Text(entry.key,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ),
                          Text(
                            '${fmtKRW(amt)} ',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: remain == 0 ? AppColors.emeraldDark : AppColors.primary,
                            ),
                          ),
                          Text('/ 목표 ${fmtMan(target)}',
                              style: const TextStyle(fontSize: 11, color: AppColors.inkMuted)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 8,
                          backgroundColor: const Color(0xFFE2E8F0),
                          color: remain == 0 ? AppColors.emerald : AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        remain == 0
                            ? '전월 실적 기준 달성 완료 (추가 결제 시 혜택 한도 확인)'
                            : '다음 실적 구간까지 ${fmtKRW(remain)} 남음',
                        style: const TextStyle(fontSize: 11, color: AppColors.inkSecondary),
                      ),
                    ],
                  ),
                );
              }),
            ],
        ],
      ),
    );
  }

  Widget _buildTopMerchantsCard(AnalyticsSummary d) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('자주 결제한 가맹점 TOP 5',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          const Text('건수 및 누적 금액 기준',
              style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
          const SizedBox(height: 12),
          if (d.merchantTop5.isEmpty)
            const Text('가맹점 데이터가 없습니다.',
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted))
          else
            for (var i = 0; i < d.merchantTop5.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: i == 0 ? AppColors.primary : const Color(0xFFE2E8F0),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: i == 0 ? Colors.white : AppColors.inkPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.merchantTop5[i].name,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${d.merchantTop5[i].category} · ${d.merchantTop5[i].count}회',
                            style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      fmtKRW(d.merchantTop5[i].total),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildTransactionTableCard(List<CardTransaction> filtered, List<String> uniqueCats) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runAlignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('카드 이용내역 상세 (${filtered.length}건)',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const Text('편한가계부 스타일 — 결제 유형·카테고리 필터 및 개별 삭제 지원',
                      style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 148,
                    child: DropdownButtonFormField<String>(
                      initialValue: _payFilter,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('결제유형 전체', style: TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: '일시불', child: Text('일시불', style: TextStyle(fontSize: 12))),
                        DropdownMenuItem(value: '할부', child: Text('할부', style: TextStyle(fontSize: 12))),
                        DropdownMenuItem(value: '리볼빙', child: Text('리볼빙', style: TextStyle(fontSize: 12))),
                      ],
                      onChanged: (v) => setState(() => _payFilter = v ?? 'all'),
                    ),
                  ),
                  SizedBox(
                    width: 144,
                    child: DropdownButtonFormField<String>(
                      initialValue: _catFilter,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('카테고리 전체', style: TextStyle(fontSize: 12))),
                        ...uniqueCats.map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(c,
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (v) => setState(() => _catFilter = v ?? 'all'),
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: '가맹점·카드 검색...',
                        prefixIcon: Icon(Icons.search, size: 16),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      style: const TextStyle(fontSize: 12),
                      onChanged: (v) => setState(() => _search = v.trim()),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text('조건에 맞는 이용내역이 없습니다.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted)),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 48,
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('이용일', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('카드명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('가맹점', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('카테고리', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('결제유형', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(numeric: true, label: Text('당월 청구액', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('삭제', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                ],
                rows: filtered.map((tx) {
                  final (bg, fg) = tx.payType == '리볼빙'
                      ? (AppColors.roseSoft, AppColors.roseDark)
                      : tx.payType == '할부'
                          ? (AppColors.amberSoft, AppColors.amberDark)
                          : (AppColors.primarySoft, AppColors.primaryDark);
                  final payLabel = tx.payType == '할부'
                      ? '할부 (${tx.instCurrent}/${tx.instTotal}회)'
                      : tx.payType;
                  return DataRow(cells: [
                    DataCell(Text(tx.date, style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary))),
                    DataCell(Text(tx.cardName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    DataCell(Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tx.merchant, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        if (tx.isRecurring) ...[
                          const SizedBox(width: 6),
                          const PillBadge(text: '정기', bg: AppColors.indigoSoft, fg: AppColors.indigoDark),
                        ],
                      ],
                    )),
                    DataCell(Text(tx.category, style: const TextStyle(fontSize: 12))),
                    DataCell(PillBadge(text: payLabel, bg: bg, fg: fg)),
                    DataCell(Text(fmtKRW(tx.amount),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800))),
                    DataCell(IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.inkMuted),
                      onPressed: () =>
                          ref.read(cardFlowProvider.notifier).deleteTransaction(tx.id),
                    )),
                  ]);
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary)),
      ],
    );
  }
}

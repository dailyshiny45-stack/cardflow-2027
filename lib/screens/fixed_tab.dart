import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/categories.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/fixed_expense_item.dart';
import '../providers/app_state_provider.dart';
import '../widgets/common_cards.dart';

class FixedTab extends ConsumerStatefulWidget {
  const FixedTab({super.key});

  @override
  ConsumerState<FixedTab> createState() => _FixedTabState();
}

class _FixedTabState extends ConsumerState<FixedTab> {
  String _newCat = kFixedCategories.first;
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  static const List<Color> _palette = [
    Color(0xFF475569),
    Color(0xFF6366F1),
    Color(0xFF2563EB),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFF43F5E),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF14B8A6),
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(cardFlowProvider);
    final notifier = ref.read(cardFlowProvider.notifier);
    final rent = appState.config.monthlyRent;
    final items = appState.fixedExpenses;

    final exRentSum = items.fold<int>(0, (s, it) => s + it.amount);
    final withRentSum = exRentSum + rent;

    final catTotals = <String, int>{};
    for (final it in items) {
      catTotals[it.category] = (catTotals[it.category] ?? 0) + it.amount;
    }
    final sortedCats = catTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final chartEntries = [
      if (rent > 0) MapEntry('월세', rent),
      ...sortedCats,
    ];

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PillBadge(text: '카드 명세서 기반 · 직접 수정 가능', bg: AppColors.indigoSoft, fg: AppColors.indigoDark),
                  SizedBox(height: 6),
                  Text('월 고정지출 분류별 상세 (통신비 · 전기비 · 가스비 · 구독 등)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text('카드 명세서의 고정 지출을 세부 종류별로 자동 분류하며 금액과 분류를 직접 편집할 수 있습니다.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      final cnt = await notifier.syncFixedFromCardTransactions();
                      if (cnt == 0 && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('카드 내역에서 자동 감지된 고정지출이 없습니다. 직접 추가해 보세요.')),
                        );
                      }
                    },
                    style: FilledButton.styleFrom(backgroundColor: AppColors.indigo),
                    icon: const Icon(Icons.sync, size: 16),
                    label: const Text('카드 내역에서 자동 불러오기', style: TextStyle(fontSize: 12)),
                  ),
                  OutlinedButton(
                    onPressed: () => notifier.clearFixedExpenses(),
                    child: const Text('초기화', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 4 KPIs
          ResponsiveGrid(
            mobileCols: 2,
            tabletCols: 2,
            desktopCols: 4,
            children: [
              KpiCard(
                label: '고정지출 합계 (월세 제외)',
                value: fmtKRW(exRentSum),
                valueColor: AppColors.indigoDark,
                subtitle: '${items.length}개 항목 등록',
                backgroundColor: AppColors.surfaceMuted,
              ),
              KpiCard(
                label: '월세 포함 총 고정지출',
                value: fmtKRW(withRentSum),
                subtitle: '월세 ${fmtKRW(rent)} 반영',
                backgroundColor: AppColors.surfaceMuted,
              ),
              KpiCard(
                label: '연간 고정지출 (12개월)',
                value: fmtKRW(withRentSum * 12),
                subtitle: '월세 + 고정지출 기준',
                backgroundColor: AppColors.surfaceMuted,
              ),
              KpiCard(
                label: '가장 큰 분류 (월세 제외)',
                value: sortedCats.isNotEmpty ? sortedCats.first.key : '-',
                valueColor: AppColors.indigoDark,
                subtitle: sortedCats.isNotEmpty ? fmtKRW(sortedCats.first.value) : '등록 없음',
                backgroundColor: AppColors.indigoSoft,
                borderColor: const Color(0xFFC7D2FE),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Donut Chart + Category Cards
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
                  const Text('월 고정지출 분류 비중 (월세 포함)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 200,
                    child: chartEntries.isEmpty
                        ? const Center(child: Text('표시할 데이터가 없습니다.'))
                        : PieChart(
                            PieChartData(
                              centerSpaceRadius: 46,
                              sectionsSpace: 2,
                              sections: [
                                for (var i = 0; i < chartEntries.length; i++)
                                  PieChartSectionData(
                                    value: chartEntries[i].value.toDouble(),
                                    color: _palette[i % _palette.length],
                                    radius: 40,
                                    title: '',
                                  ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < chartEntries.length; i++)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _palette[i % _palette.length],
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text('${chartEntries[i].key} (${fmtMan(chartEntries[i].value)})',
                                style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            right: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('분류별 월 금액 한눈에 보기',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                if (sortedCats.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Center(
                      child: Text(
                        '아직 등록된 고정지출이 없습니다. 상단의 "카드 내역에서 자동 불러오기"를 누르거나 아래에서 직접 추가해 주세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                      ),
                    ),
                  )
                else
                  ResponsiveGrid(
                    mobileCols: 2,
                    tabletCols: 3,
                    desktopCols: 3,
                    children: sortedCats.map((e) {
                      final pct = exRentSum > 0 ? ((e.value / exRentSum) * 100).round() : 0;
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
                            Text(e.key,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.inkSecondary)),
                            const SizedBox(height: 4),
                            Text(fmtKRW(e.value),
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.indigoDark)),
                            const SizedBox(height: 2),
                            Text('고정지출의 $pct% · 연 ${fmtMan(e.value * 12)}',
                                style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted)),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Add Manual Fixed Expense Form
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<String>(
                    initialValue: _newCat,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '분류'),
                    items: kFixedCategories
                        .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(c,
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _newCat = v ?? kFixedCategories.first),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '항목명',
                      hintText: '예: SKT, 한전, 티빙',
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '월 금액 (원)',
                      hintText: '예: 65000',
                    ),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = _nameCtrl.text.trim();
                    final amt = int.tryParse(_amountCtrl.text.replaceAll(',', '').trim()) ?? 0;
                    if (name.isEmpty || amt <= 0) return;
                    await notifier.addFixedExpense(
                      category: _newCat,
                      name: name,
                      amount: amt,
                    );
                    _nameCtrl.clear();
                    _amountCtrl.clear();
                  },
                  style: FilledButton.styleFrom(backgroundColor: AppColors.inkPrimary),
                  child: const Text('+ 추가'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Editable Fixed Expense Table
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('등록된 월 고정지출이 없습니다.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted)),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 44,
                dataRowMaxHeight: 52,
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('분류', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('항목명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(numeric: true, label: Text('월 금액 (탭하여 수정)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(numeric: true, label: Text('연간 금액', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  DataColumn(label: Text('삭제', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                ],
                rows: items.map((it) {
                  return DataRow(cells: [
                    DataCell(
                      DropdownButton<String>(
                        value: kFixedCategories.contains(it.category) ? it.category : '기타 고정지출',
                        underline: const SizedBox.shrink(),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.inkPrimary),
                        items: kFixedCategories
                            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateFixedExpense(it.copyWith(category: v));
                          }
                        },
                      ),
                    ),
                    DataCell(
                      InkWell(
                        onTap: () => _editFixedItem(context, notifier, it),
                        child: Text(it.name,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    DataCell(
                      InkWell(
                        onTap: () => _editFixedItem(context, notifier, it),
                        child: Text(
                          fmtKRW(it.amount),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.indigoDark,
                            decoration: TextDecoration.underline,
                            decorationStyle: TextDecorationStyle.dotted,
                          ),
                        ),
                      ),
                    ),
                    DataCell(Text(fmtKRW(it.amount * 12),
                        style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary))),
                    DataCell(IconButton(
                      icon: const Icon(Icons.close, size: 18, color: AppColors.inkMuted),
                      onPressed: () => notifier.deleteFixedExpense(it.id),
                    )),
                  ]);
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _editFixedItem(
    BuildContext context,
    CardFlowNotifier notifier,
    FixedExpenseItem item,
  ) async {
    final nameCtrl = TextEditingController(text: item.name);
    final amtCtrl = TextEditingController(text: item.amount.toString());
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('고정지출 항목 수정', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: '항목명')),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '월 금액 (원)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('저장')),
        ],
      ),
    );
    if (saved == true) {
      final nextName = nameCtrl.text.trim();
      final nextAmt = int.tryParse(amtCtrl.text.replaceAll(',', '').trim()) ?? item.amount;
      if (nextName.isNotEmpty) {
        await notifier.updateFixedExpense(item.copyWith(name: nextName, amount: nextAmt));
      }
    }
  }
}

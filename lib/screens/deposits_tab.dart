import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/app_state_provider.dart';
import '../services/excel_parser_service.dart';
import '../widgets/common_cards.dart';
import '../widgets/file_io_helper.dart';

class DepositsTab extends ConsumerStatefulWidget {
  const DepositsTab({super.key});

  @override
  ConsumerState<DepositsTab> createState() => _DepositsTabState();
}

class _DepositsTabState extends ConsumerState<DepositsTab> {
  final _dateCtrl = TextEditingController(text: '2026-12-29');
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  String _newStatus = 'paid';

  String _filterMonth = 'all';
  String _filterStatus = 'all';
  String _filterSearch = '';

  @override
  void dispose() {
    _dateCtrl.dispose();
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadDepositExcel() async {
    final files = await FileIoHelper.pickExcelOrCsvFiles();
    if (files.isEmpty) return;
    final parsed = ExcelParserService.parseDepositFiles(files);
    if (!mounted) return;
    if (parsed.records.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('입금 내역 표(날짜·입금자명·입금액)를 찾지 못했습니다.')),
      );
      return;
    }
    await ref.read(cardFlowProvider.notifier).prependDeposits(parsed.records);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('통장 입금 내역 ${parsed.records.length}건을 불러왔습니다.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(cardFlowProvider);
    final notifier = ref.read(cardFlowProvider.notifier);
    final allDeposits = appState.deposits;

    final months = allDeposits
        .map((d) => d.date.length >= 7 ? d.date.substring(0, 7) : '')
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));

    if (_filterMonth != 'all' && !months.contains(_filterMonth)) {
      _filterMonth = 'all';
    }

    final filtered = allDeposits.where((item) {
      if (_filterMonth != 'all' && !item.date.startsWith(_filterMonth)) return false;
      if (_filterStatus != 'all' && item.status != _filterStatus) return false;
      if (_filterSearch.isNotEmpty) {
        final q = _filterSearch.toLowerCase();
        if (!item.payerName.toLowerCase().contains(q) &&
            !item.memo.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    var totalAmt = 0;
    var paidAmt = 0;
    var paidCnt = 0;
    var unpaidAmt = 0;
    var unpaidCnt = 0;
    final byName = <String, _PayerSummary>{};

    for (final item in filtered) {
      totalAmt += item.amount;
      final acc = byName.putIfAbsent(item.payerName, () => _PayerSummary(item.payerName));
      acc.cnt += 1;
      if (item.isPaid) {
        paidAmt += item.amount;
        paidCnt += 1;
        acc.paid += item.amount;
      } else {
        unpaidAmt += item.amount;
        unpaidCnt += 1;
        acc.unpaid += item.amount;
      }
    }
    final nameList = byName.values.toList()
      ..sort((a, b) => (b.paid + b.unpaid).compareTo(a.paid + a.unpaid));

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
                  PillBadge(text: '거래처 · 이름별 입금 추적', bg: AppColors.emeraldSoft, fg: AppColors.emeraldDark),
                  SizedBox(height: 6),
                  Text('통장 입금 내역 관리 (입금완료 / 미입금 체크)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text('통장 입금 내역 엑셀(.xlsx, .xls, .csv)을 올려 이름별·날짜별·월별 금액을 확인하고 원클릭으로 체크하세요.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _uploadDepositExcel,
                    style: FilledButton.styleFrom(backgroundColor: AppColors.emeraldDark),
                    icon: const Icon(Icons.upload_file, size: 16),
                    label: const Text('입금 엑셀 업로드', style: TextStyle(fontSize: 12)),
                  ),
                  OutlinedButton(
                    onPressed: () => notifier.clearDeposits(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.roseDark,
                      side: const BorderSide(color: Color(0xFFFECDD3)),
                    ),
                    child: const Text('입금 전체 초기화', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 4 KPI Cards
          ResponsiveGrid(
            mobileCols: 2,
            tabletCols: 2,
            desktopCols: 4,
            children: [
              KpiCard(
                label: '총 관리 금액',
                value: fmtKRW(totalAmt),
                subtitle: '총 ${filtered.length}건',
                backgroundColor: AppColors.surfaceMuted,
              ),
              KpiCard(
                label: '입금완료',
                value: fmtKRW(paidAmt),
                valueColor: AppColors.emeraldDark,
                subtitle: '$paidCnt건 입금완료',
                subtitleColor: AppColors.emeraldDark,
                backgroundColor: AppColors.emeraldSoft,
                borderColor: const Color(0xFFA7F3D0),
              ),
              KpiCard(
                label: '미입금 (확인 필요)',
                value: fmtKRW(unpaidAmt),
                valueColor: AppColors.rose,
                subtitle: '$unpaidCnt건 미입금',
                subtitleColor: AppColors.roseDark,
                backgroundColor: AppColors.roseSoft,
                borderColor: const Color(0xFFFECDD3),
              ),
              KpiCard(
                label: '등록 이름(거래처) 수',
                value: '${byName.length}곳',
                valueColor: AppColors.primaryDark,
                subtitle: _filterMonth == 'all' ? '전체 월 기준' : '$_filterMonth 기준',
                subtitleColor: AppColors.primaryDark,
                backgroundColor: AppColors.primarySoft,
                borderColor: const Color(0xFFBFDBFE),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Manual Add Deposit Form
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
                  width: 126,
                  child: TextField(
                    controller: _dateCtrl,
                    decoration: const InputDecoration(labelText: '날짜'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '입금자명 (거래처명)',
                      hintText: '예: (주)OOO, 홍길동',
                    ),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(
                  width: 126,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '금액 (원)', hintText: '500000'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                SizedBox(
                  width: 132,
                  child: DropdownButtonFormField<String>(
                    initialValue: _newStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '상태'),
                    items: const [
                      DropdownMenuItem(value: 'paid', child: Text('입금완료', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: 'unpaid', child: Text('미입금', style: TextStyle(fontSize: 12))),
                    ],
                    onChanged: (v) => setState(() => _newStatus = v ?? 'paid'),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _memoCtrl,
                    decoration: const InputDecoration(labelText: '메모 (선택)', hintText: '청구서/항목'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = _nameCtrl.text.trim();
                    final amt = int.tryParse(_amountCtrl.text.replaceAll(',', '').trim()) ?? 0;
                    if (name.isEmpty || amt <= 0) return;
                    await notifier.addDeposit(
                      date: _dateCtrl.text.trim().isEmpty ? '2026-12-29' : _dateCtrl.text.trim(),
                      payerName: name,
                      amount: amt,
                      status: _newStatus,
                      memo: _memoCtrl.text.trim(),
                    );
                    _nameCtrl.clear();
                    _amountCtrl.clear();
                    _memoCtrl.clear();
                  },
                  style: FilledButton.styleFrom(backgroundColor: AppColors.emeraldDark),
                  child: const Text('추가'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Filters
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String>(
                  initialValue: _filterMonth,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                  items: [
                    const DropdownMenuItem(value: 'all', child: Text('전체 월', style: TextStyle(fontSize: 12))),
                    ...months.map((m) => DropdownMenuItem(value: m, child: Text(m, style: TextStyle(fontSize: 12)))),
                  ],
                  onChanged: (v) => setState(() => _filterMonth = v ?? 'all'),
                ),
              ),
              SizedBox(
                width: 136,
                child: DropdownButtonFormField<String>(
                  initialValue: _filterStatus,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('상태 전체', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'paid', child: Text('입금완료', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'unpaid', child: Text('미입금', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (v) => setState(() => _filterStatus = v ?? 'all'),
                ),
              ),
              SizedBox(
                width: 185,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: '입금자명·거래처 검색...',
                    prefixIcon: Icon(Icons.search, size: 16),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  style: const TextStyle(fontSize: 12),
                  onChanged: (v) => setState(() => _filterSearch = v.trim()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Grouped by Name + Date Detail Table
          ResponsiveTwoPane(
            leftFlex: 5,
            rightFlex: 7,
            left: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('이름(거래처)별 입금 합계',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: nameList.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('표시할 입금자 내역이 없습니다.',
                                style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
                          ),
                        )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowHeight: 36,
                            dataRowMinHeight: 40,
                            dataRowMaxHeight: 46,
                            columnSpacing: 14,
                            columns: const [
                              DataColumn(label: Text('입금자명', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(numeric: true, label: Text('완료 금액', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(numeric: true, label: Text('미입금', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(label: Text('상태', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                            ],
                            rows: nameList.map((n) {
                              return DataRow(cells: [
                                DataCell(Text('${n.name} (${n.cnt}건)',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                                DataCell(Text(fmtKRW(n.paid),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.emeraldDark))),
                                DataCell(Text(fmtKRW(n.unpaid),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: n.unpaid > 0 ? AppColors.rose : AppColors.inkMuted,
                                    ))),
                                DataCell(PillBadge(
                                  text: n.unpaid > 0 ? '미입금 있음' : '완료',
                                  bg: n.unpaid > 0 ? AppColors.roseSoft : AppColors.emeraldSoft,
                                  fg: n.unpaid > 0 ? AppColors.roseDark : AppColors.emeraldDark,
                                )),
                              ]);
                            }).toList(),
                          ),
                        ),
                ),
              ],
            ),
            right: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('날짜별 · 월별 상세 내역 (클릭해 입금완료 전환)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: filtered.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('입금 내역 엑셀을 올리거나 위에서 직접 추가해 주세요.',
                                style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
                          ),
                        )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowHeight: 36,
                            dataRowMinHeight: 42,
                            dataRowMaxHeight: 48,
                            columnSpacing: 14,
                            columns: const [
                              DataColumn(label: Text('날짜', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(label: Text('입금자명(거래처)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(numeric: true, label: Text('금액', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(label: Text('메모', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(label: Text('입금 여부', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                              DataColumn(label: Text('삭제', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                            ],
                            rows: filtered.map((item) {
                              return DataRow(cells: [
                                DataCell(Text(item.date,
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary))),
                                DataCell(Text(item.payerName,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                                DataCell(Text(fmtKRW(item.amount),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                                DataCell(Text(item.memo.isEmpty ? '-' : item.memo,
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted))),
                                DataCell(
                                  InkWell(
                                    onTap: () => notifier.toggleDepositStatus(item.id),
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: item.isPaid ? AppColors.emeraldDark : AppColors.roseSoft,
                                        borderRadius: BorderRadius.circular(999),
                                        border: item.isPaid
                                            ? null
                                            : Border.all(color: const Color(0xFFFECDD3)),
                                      ),
                                      child: Text(
                                        item.isPaid ? '✓ 입금완료' : '미입금',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: item.isPaid ? Colors.white : AppColors.roseDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(IconButton(
                                  icon: const Icon(Icons.close, size: 16, color: AppColors.inkMuted),
                                  onPressed: () => notifier.deleteDeposit(item.id),
                                )),
                              ]);
                            }).toList(),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PayerSummary {
  _PayerSummary(this.name);
  final String name;
  int paid = 0;
  int unpaid = 0;
  int cnt = 0;
}

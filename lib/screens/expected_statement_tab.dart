import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/categories.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/analytics_provider.dart';
import '../providers/app_state_provider.dart';
import '../services/analytics_service.dart';
import '../widgets/common_cards.dart';

class ExpectedStatementTab extends ConsumerStatefulWidget {
  const ExpectedStatementTab({super.key});

  @override
  ConsumerState<ExpectedStatementTab> createState() => _ExpectedStatementTabState();
}

class _ExpectedStatementTabState extends ConsumerState<ExpectedStatementTab> {
  // New planned installment form
  final _nameCtrl = TextEditingController();
  final _totalCtrl = TextEditingController();
  String _instCardName = kMajorCardIssuers.first;
  int _instMonths = 6;
  int _startMonth = 1;
  int _selectedMonth = 1;

  // Global monthly default fields (1~12월 일괄 반영)
  final _incomeCtrl = TextEditingController();
  final _fixedCtrl = TextEditingController();
  final _groceryCtrl = TextEditingController();
  final _rentCtrl = TextEditingController();
  final _overdraftCtrl = TextEditingController();
  final _revPrincipalCtrl = TextEditingController();
  final _revAprCtrl = TextEditingController();

  final _incomeFocus = FocusNode();
  final _fixedFocus = FocusNode();
  final _groceryFocus = FocusNode();
  final _rentFocus = FocusNode();
  final _overdraftFocus = FocusNode();
  final _revPrincipalFocus = FocusNode();
  final _revAprFocus = FocusNode();

  bool _globalDirty = false;
  int _lastSyncedRevision = -1;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _totalCtrl.dispose();
    _incomeCtrl.dispose();
    _fixedCtrl.dispose();
    _groceryCtrl.dispose();
    _rentCtrl.dispose();
    _overdraftCtrl.dispose();
    _revPrincipalCtrl.dispose();
    _revAprCtrl.dispose();
    _incomeFocus.dispose();
    _fixedFocus.dispose();
    _groceryFocus.dispose();
    _rentFocus.dispose();
    _overdraftFocus.dispose();
    _revPrincipalFocus.dispose();
    _revAprFocus.dispose();
    super.dispose();
  }

  void _syncTextIfUnfocused(TextEditingController ctrl, FocusNode focus, String value) {
    if (!focus.hasFocus && ctrl.text != value) {
      ctrl.text = value;
    }
  }

  int _parseWon(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  int? _parseOptionalWon(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final cleaned = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return null;
    return int.tryParse(cleaned);
  }

  double _parseApr(String raw, double fallback) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(cleaned) ?? fallback;
  }

  Future<void> _applyGlobalChanges(CardFlowNotifier notifier, double currentApr) async {
    final income = _parseWon(_incomeCtrl.text);
    final rent = _parseWon(_rentCtrl.text);
    final grocery = _parseWon(_groceryCtrl.text);
    final fixedOpt = _parseOptionalWon(_fixedCtrl.text);
    final overdraftOpt = _parseOptionalWon(_overdraftCtrl.text);
    final revPrin = _parseWon(_revPrincipalCtrl.text);
    final revApr = _parseApr(_revAprCtrl.text, currentApr);

    await notifier.applyExpectedStatementDefaults(
      monthlyIncome: income,
      monthlyRent: rent,
      expectedGroceryMonthly: grocery,
      expectedFixedMonthlyOverride: fixedOpt,
      clearFixedOverride: fixedOpt == null,
      expectedOverdraftMonthlyOverride: overdraftOpt,
      clearOverdraftOverride: overdraftOpt == null,
      revolvingMonthlyPrincipal: revPrin,
      revolvingApr: revApr,
    );
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() => _globalDirty = false);
    }
  }

  Future<void> _resetGlobalChanges(CardFlowNotifier notifier) async {
    await notifier.resetExpectedStatementDefaults();
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() {
        _globalDirty = false;
        _lastSyncedRevision = -1;
      });
    }
  }

  Future<void> _submitPlannedInstallment(CardFlowNotifier notifier) async {
    final total = _parseWon(_totalCtrl.text);
    if (total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('추가할 할부의 총 결제 금액을 입력해 주세요.')),
      );
      return;
    }
    await notifier.addPlannedInstallment(
      name: _nameCtrl.text,
      totalAmount: total,
      months: _instMonths,
      startMonth: _startMonth,
      cardName: _instCardName,
    );
    _nameCtrl.clear();
    _totalCtrl.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(cardFlowProvider);
    final notifier = ref.read(cardFlowProvider.notifier);
    final stmt = ref.watch(expectedStatementProvider);
    final summary = ref.watch(analyticsSummaryProvider);
    final plan = ref.watch(savingsPlanProvider);
    final cfg = appState.config;

    // Sync controllers from state when not actively editing unsaved changes
    if (!_globalDirty || _lastSyncedRevision != appState.envelope.revision) {
      if (!_globalDirty) {
        _syncTextIfUnfocused(_incomeCtrl, _incomeFocus, cfg.monthlyIncome.toString());
        _syncTextIfUnfocused(
          _fixedCtrl,
          _fixedFocus,
          cfg.expectedFixedMonthlyOverride != null
              ? cfg.expectedFixedMonthlyOverride.toString()
              : '',
        );
        _syncTextIfUnfocused(
          _groceryCtrl,
          _groceryFocus,
          cfg.expectedGroceryMonthly > 0 ? cfg.expectedGroceryMonthly.toString() : '',
        );
        _syncTextIfUnfocused(_rentCtrl, _rentFocus, cfg.monthlyRent.toString());
        _syncTextIfUnfocused(
          _overdraftCtrl,
          _overdraftFocus,
          cfg.expectedOverdraftMonthlyOverride != null
              ? cfg.expectedOverdraftMonthlyOverride.toString()
              : '',
        );
        _syncTextIfUnfocused(
          _revPrincipalCtrl,
          _revPrincipalFocus,
          cfg.revolvingMonthlyPrincipal > 0 ? cfg.revolvingMonthlyPrincipal.toString() : '',
        );
        _syncTextIfUnfocused(_revAprCtrl, _revAprFocus, cfg.revolvingApr.toStringAsFixed(1));
        _lastSyncedRevision = appState.envelope.revision;
      }
    }

    final previewTotal = _parseWon(_totalCtrl.text);
    final previewMonthly = previewTotal > 0 ? (previewTotal / _instMonths).round() : 0;
    final previewEndMonth = _startMonth + _instMonths - 1;

    final maxY = math.max(
      1000000.0,
      stmt.rows.fold<int>(0, (m, r) => math.max(m, r.totalPayment)) * 1.18,
    );
    final selectedRow = stmt.rows[(_selectedMonth - 1).clamp(0, 11)];
    final hasAddedActive = stmt.activePlannedCount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Dark Hero Banner
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: hasAddedActive
                              ? const Color(0xFFF59E0B).withValues(alpha: 0.25)
                              : const Color(0xFF10B981).withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          hasAddedActive
                              ? '추가 할부 ${stmt.activePlannedCount}건 시뮬레이션 적용 중'
                              : '기본 조건: 추가 할부 없음 (기존 할부만 반영)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: hasAddedActive
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFFA7F3D0),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          cfg.expectedOverdraftMonthlyOverride != null
                              ? '마통 직접 입력 (${fmtKRW(cfg.expectedOverdraftMonthlyOverride!)}/월)'
                              : '마통 선택지 ${stmt.activeOverdraftMode} 연동',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFDBEAFE),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '2027년 1~12월 예상 명세서 (월별 예상 결제대금)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '기존 할부·리볼빙, 고정지출, 예상 장보기, 마통 이자·상환, 월세를 한눈에 합산합니다. '
                    '아래에서 매월 기준 금액이나 특정 월의 금액을 직접 수정해 바로 반영할 수 있습니다.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1)),
                  ),
                ],
              );

              final right = Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '2027년 연간 예상 총 결제대금',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFFBFDBFE)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fmtKRW(stmt.sumTotalPayment),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '월 평균 ${fmtKRW(stmt.avgMonthlyTotal)} (카드 평균 ${fmtKRW((stmt.sumCardExpected / 12).round())})',
                      style: const TextStyle(fontSize: 11, color: Color(0xFFE2E8F0)),
                    ),
                    if (stmt.sumAddedInstallment > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        '기본(할부 무추가) 대비 연 +${fmtKRW(stmt.sumAddedInstallment)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFDE68A),
                        ),
                      ),
                    ],
                  ],
                ),
              );

              if (c.maxWidth < 740) {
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
                    constraints: const BoxConstraints(minWidth: 250),
                    child: right,
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // 2. 4 KPI Summary Cards
        ResponsiveGrid(
          mobileCols: 2,
          tabletCols: 2,
          desktopCols: 4,
          children: [
            KpiCard(
              label: '최고 예상 결제 월',
              value: fmtKRW(stmt.peakMonthRow.totalPayment),
              subtitle:
                  '2027년 ${stmt.peakMonthRow.month}월 · 카드 ${fmtMan(stmt.peakMonthRow.cardBillExpected)}',
              badgeText: '${stmt.peakMonthRow.month}월 피크',
              badgeBg: AppColors.roseSoft,
              badgeFg: AppColors.roseDark,
              valueColor: AppColors.roseDark,
            ),
            KpiCard(
              label: '최저 예상 결제 월',
              value: fmtKRW(stmt.lowestMonthRow.totalPayment),
              subtitle:
                  '2027년 ${stmt.lowestMonthRow.month}월 · 카드 ${fmtMan(stmt.lowestMonthRow.cardBillExpected)}',
              badgeText: '${stmt.lowestMonthRow.month}월 최소',
              badgeBg: AppColors.emeraldSoft,
              badgeFg: AppColors.emeraldDark,
              valueColor: AppColors.emeraldDark,
            ),
            KpiCard(
              label: '연간 할부 · 리볼빙 합계',
              value: fmtKRW(
                stmt.sumExistingInstallment + stmt.sumAddedInstallment + stmt.sumRevolving,
              ),
              subtitle:
                  '기존할부 ${fmtMan(stmt.sumExistingInstallment)} · 추가 ${fmtMan(stmt.sumAddedInstallment)} · 리볼빙 ${fmtMan(stmt.sumRevolving)}',
              badgeText: summary.lastActiveMonth == 0
                  ? '기존할부 0'
                  : '기존 ${summary.lastActiveMonth}월 종료',
              badgeBg: AppColors.primarySoft,
              badgeFg: AppColors.primaryDark,
              valueColor: AppColors.primaryDark,
            ),
            KpiCard(
              label: '연간 수입 대비 잔여 여력',
              value: '${stmt.sumRemaining >= 0 ? '+' : ''}${fmtKRW(stmt.sumRemaining)}',
              subtitle: '월 수입 ${fmtMan(stmt.monthlyIncome)} × 12개월 기준',
              badgeText: stmt.sumRemaining >= 0 ? '흑자 예상' : '적자 주의',
              badgeBg: stmt.sumRemaining >= 0 ? AppColors.emeraldSoft : AppColors.roseSoft,
              badgeFg: stmt.sumRemaining >= 0 ? AppColors.emeraldDark : AppColors.roseDark,
              valueColor: stmt.sumRemaining >= 0 ? AppColors.emeraldDark : AppColors.roseDark,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 3. Editable Global Defaults (1~12월 전체 일괄 반영)
        SectionCard(
          borderColor: _globalDirty ? AppColors.primary : AppColors.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '예상 명세서 금액 직접 수정 (1~12월 일괄 반영)',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '고정지출, 예상 장보기, 월세, 마통, 월 수입, 리볼빙 상환액을 수정하고 [변경 사항 반영]을 누르면 즉시 계산됩니다.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      PillBadge(
                        text: '고정지출: ${stmt.fixedSourceLabel}',
                        bg: AppColors.indigoSoft,
                        fg: AppColors.indigoDark,
                      ),
                      if (_globalDirty)
                        const PillBadge(
                          text: '미반영 수정 있음',
                          bg: AppColors.amberSoft,
                          fg: AppColors.amberDark,
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ResponsiveGrid(
                mobileCols: 1,
                tabletCols: 2,
                desktopCols: 3,
                children: [
                  _EditableAmountField(
                    label: '고정지출 (월세 제외)',
                    controller: _fixedCtrl,
                    focusNode: _fixedFocus,
                    hintText: '비우면 자동 (${fmtKRW(stmt.autoFixedExRent)})',
                    helperText: cfg.expectedFixedMonthlyOverride != null
                        ? '직접 수정 적용 중 · 자동연동값 ${fmtKRW(stmt.autoFixedExRent)}'
                        : '현재 자동연동 적용 중: ${fmtKRW(stmt.autoFixedExRent)}/월',
                    onChanged: () => setState(() => _globalDirty = true),
                    onSubmitted: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                  ),
                  _EditableAmountField(
                    label: '예상 장보기 (매월)',
                    controller: _groceryCtrl,
                    focusNode: _groceryFocus,
                    hintText: '비우면 자동 (${fmtKRW(plan.autoGrocery)})',
                    helperText: cfg.expectedGroceryMonthly > 0
                        ? '직접 수정 적용 중 · 장보기 탭 자동값 ${fmtKRW(plan.autoGrocery)}'
                        : '장보기 탭 자동계산 적용 중: ${fmtKRW(plan.autoGrocery)}/월',
                    onChanged: () => setState(() => _globalDirty = true),
                    onSubmitted: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                  ),
                  _EditableAmountField(
                    label: '월세 (매월)',
                    controller: _rentCtrl,
                    focusNode: _rentFocus,
                    helperText: '현재 반영 중: ${fmtKRW(stmt.baseRent)}/월',
                    onChanged: () => setState(() => _globalDirty = true),
                    onSubmitted: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                  ),
                  _EditableAmountField(
                    label: '마통 이자·상환 (매월 직접 입력)',
                    controller: _overdraftCtrl,
                    focusNode: _overdraftFocus,
                    hintText: '비우면 선택지 ${stmt.activeOverdraftMode} 자동 연동',
                    helperText: cfg.expectedOverdraftMonthlyOverride != null
                        ? '직접 수정 적용 중 (${fmtKRW(cfg.expectedOverdraftMonthlyOverride!)}/월)'
                        : '현재 선택지 ${stmt.activeOverdraftMode} 스케줄 적용 중 (연 ${fmtKRW(stmt.sumOverdraft)})',
                    onChanged: () => setState(() => _globalDirty = true),
                    onSubmitted: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                  ),
                  _EditableAmountField(
                    label: '월 수입 (잔여 여력 기준)',
                    controller: _incomeCtrl,
                    focusNode: _incomeFocus,
                    helperText: '현재 반영 중: ${fmtKRW(stmt.monthlyIncome)}/월',
                    onChanged: () => setState(() => _globalDirty = true),
                    onSubmitted: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: _EditableAmountField(
                              label: '리볼빙 월 원금 상환',
                              controller: _revPrincipalCtrl,
                              focusNode: _revPrincipalFocus,
                              hintText: '0 (이자만)',
                              helperText: stmt.revolvingStartBalance > 0
                                  ? '잔액 ${fmtMan(stmt.revolvingStartBalance)}'
                                  : '잔액 없음 (0원)',
                              onChanged: () => setState(() => _globalDirty = true),
                              onSubmitted: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _revAprCtrl,
                              focusNode: _revAprFocus,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              onChanged: (_) => setState(() => _globalDirty = true),
                              onSubmitted: (_) => _applyGlobalChanges(notifier, cfg.revolvingApr),
                              decoration: const InputDecoration(
                                labelText: '연이율',
                                suffixText: '%',
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (stmt.revolvingStartBalance > 0) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            ActionChip(
                              label: const Text('이자만 납부', style: TextStyle(fontSize: 11)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                _revPrincipalCtrl.text = '';
                                _applyGlobalChanges(notifier, cfg.revolvingApr);
                              },
                            ),
                            ActionChip(
                              label: Text(
                                '12개월 균등 (${fmtMan((stmt.revolvingStartBalance / 12).ceil())}/월)',
                                style: const TextStyle(fontSize: 11),
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                final monthly = (stmt.revolvingStartBalance / 12).ceil();
                                _revPrincipalCtrl.text = monthly.toString();
                                _applyGlobalChanges(notifier, cfg.revolvingApr);
                              },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => _applyGlobalChanges(notifier, cfg.revolvingApr),
                    style: FilledButton.styleFrom(
                      backgroundColor: _globalDirty ? AppColors.primary : AppColors.inkPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                    label: Text(
                      _globalDirty ? '변경 사항 반영 (저장)' : '변경 사항 반영',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _resetGlobalChanges(notifier),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('자동 연동값으로 복원', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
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
                        const Expanded(
                          child: Text(
                            '마통 이자·상환 자동 스케줄 (선택 시 위 직접 입력 해제)',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          '연간 마통 지출: ${fmtKRW(stmt.sumOverdraft)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.amberDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final choice in plan.janChoices)
                          ChoiceChip(
                            selected: cfg.expectedOverdraftMonthlyOverride == null &&
                                stmt.activeOverdraftMode == choice.mode,
                            showCheckmark: false,
                            selectedColor: AppColors.amber,
                            backgroundColor: AppColors.surface,
                            label: Text(
                              choice.mode == 'A'
                                  ? '선택지 A · 2~12월 균등 (${fmtMan(choice.monthlyRepay)}/월)'
                                  : choice.mode == 'B'
                                      ? '선택지 B · 2~4월 빠른 완납 (${fmtMan(choice.monthlyRepay)}/월)'
                                      : '선택지 C · 이자만 납부 (${fmtKRW(choice.monthlyRepay)}/월)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: (cfg.expectedOverdraftMonthlyOverride == null &&
                                        stmt.activeOverdraftMode == choice.mode)
                                    ? Colors.white
                                    : AppColors.inkSecondary,
                              ),
                            ),
                            onSelected: (_) async {
                              _overdraftCtrl.text = '';
                              await notifier.updateConfig(
                                (c) => c.copyWith(clearExpectedOverdraftMonthlyOverride: true),
                              );
                              await notifier.setJanChoiceMode(choice.mode);
                              if (mounted) setState(() => _globalDirty = false);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. Optional New Installment Simulator
        SectionCard(
          borderColor: hasAddedActive ? AppColors.purple.withValues(alpha: 0.45) : AppColors.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '추가 할부 시뮬레이션 (선택 사항)',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '기본은 할부를 더 늘리지 않는 조건입니다. 새 할부를 추가할 계획이 있다면 입력해 월별 대금 변화를 확인하세요.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                  PillBadge(
                    text: hasAddedActive
                        ? '추가 할부 활성 ${stmt.activePlannedCount}건 · 연 +${fmtKRW(stmt.sumAddedInstallment)}'
                        : '현재 추가 할부 0원 (무추가 조건)',
                    bg: hasAddedActive ? const Color(0xFFF3E8FF) : AppColors.emeraldSoft,
                    fg: hasAddedActive ? const Color(0xFF6B21A8) : AppColors.emeraldDark,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, c) {
                  final isNarrow = c.maxWidth < 720;
                  final nameField = TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '할부 항목명',
                      hintText: '예: 노트북, 가전, 병원비',
                    ),
                  );
                  final amountField = TextField(
                    controller: _totalCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: '총 결제금액 (원)',
                      hintText: '예: 1200000',
                      suffixText: '원',
                    ),
                  );
                  final cardField = DropdownButtonFormField<String>(
                    initialValue: _instCardName,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '카드사'),
                    items: kSelectableCardIssuers
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _instCardName = v);
                    },
                  );
                  final monthsField = DropdownButtonFormField<int>(
                    initialValue: _instMonths,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '할부 개월'),
                    items: [2, 3, 4, 5, 6, 9, 10, 12, 18, 24, 36]
                        .map((m) => DropdownMenuItem(value: m, child: Text('$m개월')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _instMonths = v);
                    },
                  );
                  final startField = DropdownButtonFormField<int>(
                    initialValue: _startMonth,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '시작 월 (2027년)'),
                    items: List.generate(
                      12,
                      (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}월부터')),
                    ),
                    onChanged: (v) {
                      if (v != null) setState(() => _startMonth = v);
                    },
                  );
                  final addBtn = FilledButton.icon(
                    onPressed: () => _submitPlannedInstallment(notifier),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.purple,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    ),
                    icon: const Icon(Icons.add_card_rounded, size: 17),
                    label: const Text(
                      '할부 추가',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  );

                  if (isNarrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        nameField,
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(flex: 3, child: amountField),
                            const SizedBox(width: 8),
                            Expanded(flex: 2, child: cardField),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: monthsField),
                            const SizedBox(width: 8),
                            Expanded(child: startField),
                          ],
                        ),
                        const SizedBox(height: 10),
                        addBtn,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: nameField),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: cardField),
                      const SizedBox(width: 8),
                      Expanded(flex: 3, child: amountField),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: monthsField),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: startField),
                      const SizedBox(width: 8),
                      addBtn,
                    ],
                  );
                },
              ),
              if (previewTotal > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '예상 월 납부액: 약 ${fmtKRW(previewMonthly)} × $_instMonths개월 ($_instCardName · '
                  '2027년 $_startMonth월 ~ ${previewEndMonth <= 12 ? '$previewEndMonth월' : '12월 + 2028년 이월 ${previewEndMonth - 12}개월'})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.purple,
                  ),
                ),
              ],
              if (cfg.plannedInstallments.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      '등록된 추가 할부 목록 (${cfg.plannedInstallments.length}건 · 스위치를 끄면 무추가 조건과 바로 비교)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        if (hasAddedActive)
                          OutlinedButton(
                            onPressed: () => notifier.disableAllPlannedInstallments(),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('전체 끄기 (무추가 조건)', style: TextStyle(fontSize: 11.5)),
                          ),
                        OutlinedButton(
                          onPressed: () => notifier.clearPlannedInstallments(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.roseDark,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('모두 삭제', style: TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in cfg.plannedInstallments) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: item.enabled ? const Color(0xFFFAF5FF) : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: item.enabled
                            ? AppColors.purple.withValues(alpha: 0.35)
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Switch.adaptive(
                          value: item.enabled,
                          activeTrackColor: AppColors.purple,
                          onChanged: (_) => notifier.togglePlannedInstallment(item.id),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: item.enabled ? AppColors.inkPrimary : AppColors.inkMuted,
                                  decoration: item.enabled ? null : TextDecoration.lineThrough,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.cardName} · 총 ${fmtKRW(item.totalAmount)} · ${item.months}개월 '
                                '(${item.startMonth}월 ~ ${item.endMonth <= 12 ? '${item.endMonth}월' : '12월 + 2028년 ${item.endMonth - 12}개월'})',
                                style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${fmtKRW(item.monthlyApprox)}/월',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: item.enabled ? AppColors.purple : AppColors.inkMuted,
                              ),
                            ),
                            Text(
                              '2027년 ${fmtMan(item.totalIn2027)}',
                              style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                            ),
                          ],
                        ),
                        IconButton(
                          tooltip: '삭제',
                          onPressed: () => notifier.deletePlannedInstallment(item.id),
                          icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 5. Stacked Monthly Payment Bar Chart (Jan ~ Dec)
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '2027년 1월 ~ 12월 항목별 예상 결제대금 추이',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              const Text(
                '막대를 탭하면 해당 월의 상세 명세서가 아래에 표시되며, 금액도 개별 수정할 수 있습니다.',
                style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 250,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    gridData: const FlGridData(show: true, drawVerticalLine: false),
                    borderData: FlBorderData(show: false),
                    barTouchData: BarTouchData(
                      touchCallback: (event, response) {
                        final spot = response?.spot;
                        if (spot != null && event.isInterestedForInteractions) {
                          final tappedMonth = spot.touchedBarGroupIndex + 1;
                          if (tappedMonth >= 1 && tappedMonth <= 12 && tappedMonth != _selectedMonth) {
                            setState(() => _selectedMonth = tappedMonth);
                          }
                        }
                      },
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.inkPrimary,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final row = stmt.rows[group.x];
                          return BarTooltipItem(
                            '2027년 ${row.month}월\n'
                            '총 ${fmtKRW(row.totalPayment)}\n'
                            '카드 ${fmtMan(row.cardBillExpected)} · 월세/마통 ${fmtMan(row.nonCardExpected)}',
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          );
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 48,
                          getTitlesWidget: (v, _) => Text(
                            fmtMan(v.round()),
                            style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (v, _) {
                            final m = v.round() + 1;
                            final selected = m == _selectedMonth;
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '$m월',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                  color: selected ? AppColors.primary : AppColors.inkSecondary,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(12, (i) {
                      final r = stmt.rows[i];
                      final segments = <BarChartRodStackItem>[];
                      var cur = 0.0;
                      void addSeg(int val, Color color) {
                        if (val <= 0) return;
                        segments.add(BarChartRodStackItem(cur, cur + val.toDouble(), color));
                        cur += val.toDouble();
                      }

                      addSeg(r.existingInstallment, AppColors.primary);
                      addSeg(r.addedInstallment, AppColors.purple);
                      addSeg(r.revolvingTotal, AppColors.rose);
                      addSeg(r.fixedExpense, AppColors.indigo);
                      addSeg(r.expectedGrocery, AppColors.emerald);
                      addSeg(r.overdraftRepay, AppColors.amber);
                      addSeg(r.rent, AppColors.slate);

                      return BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: r.totalPayment.toDouble(),
                            width: 18,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            rodStackItems: segments,
                            color: AppColors.border,
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _LegendDot(color: AppColors.primary, label: '기존 할부'),
                  _LegendDot(color: AppColors.purple, label: '추가 할부'),
                  _LegendDot(color: AppColors.rose, label: '리볼빙'),
                  _LegendDot(color: AppColors.indigo, label: '고정지출'),
                  _LegendDot(color: AppColors.emerald, label: '예상 장보기'),
                  _LegendDot(color: AppColors.amber, label: '마통 이자·상환'),
                  _LegendDot(color: AppColors.slate, label: '월세'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 6. Selected Month Detailed Statement Card + Per-Month Direct Editor
        _SelectedMonthDetailCard(
          key: ValueKey('month-detail-${selectedRow.month}-${appState.envelope.revision}'),
          row: selectedRow,
          monthlyIncome: stmt.monthlyIncome,
          onSelectMonth: (m) => setState(() => _selectedMonth = m),
          onSaveMonthOverrides: (fields) =>
              notifier.setStatementMonthOverrides(selectedRow.month, fields),
          onResetMonthOverrides: () => notifier.clearStatementMonthOverrides(selectedRow.month),
        ),
        const SizedBox(height: 16),

        // 7. Full 1~12 Month Expected Statement Table
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '2027년 1~12월 월별 예상 명세서 전체 표',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '행을 탭하면 위 상세 명세서에서 해당 월의 금액을 개별 수정하거나 할부 내역을 볼 수 있습니다.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      PillBadge(
                        text: '연간 총 ${fmtKRW(stmt.sumTotalPayment)}',
                        bg: AppColors.primarySoft,
                        fg: AppColors.primaryDark,
                      ),
                      if (stmt.customizedMonthCount > 0)
                        OutlinedButton(
                          onPressed: () => notifier.resetAllStatementOverrides(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                          child: Text(
                            '개별 수정 복원 (${stmt.customizedMonthCount}개월)',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  showCheckboxColumn: false,
                  headingRowHeight: 38,
                  dataRowMinHeight: 40,
                  dataRowMaxHeight: 46,
                  columnSpacing: 16,
                  horizontalMargin: 10,
                  headingRowColor: WidgetStateProperty.all(AppColors.surfaceMuted),
                  columns: const [
                    DataColumn(label: Text('월', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                    DataColumn(numeric: true, label: Text('기존 할부', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.primaryDark))),
                    DataColumn(numeric: true, label: Text('추가 할부', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.purple))),
                    DataColumn(numeric: true, label: Text('리볼빙', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.roseDark))),
                    DataColumn(numeric: true, label: Text('고정지출', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.indigoDark))),
                    DataColumn(numeric: true, label: Text('예상 장보기', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.emeraldDark))),
                    DataColumn(numeric: true, label: Text('마통 이자·상환', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.amberDark))),
                    DataColumn(numeric: true, label: Text('월세', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.slate))),
                    DataColumn(numeric: true, label: Text('카드 예상액', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                    DataColumn(numeric: true, label: Text('총 예상 결제대금', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                    DataColumn(numeric: true, label: Text('수입 대비 잔여', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                  ],
                  rows: [
                    for (final r in stmt.rows)
                      DataRow(
                        selected: r.month == _selectedMonth,
                        color: WidgetStateProperty.resolveWith((states) {
                          if (r.month == _selectedMonth) {
                            return AppColors.primarySoft.withValues(alpha: 0.7);
                          }
                          return null;
                        }),
                        onSelectChanged: (_) => setState(() => _selectedMonth = r.month),
                        cells: [
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${r.month}월',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: r.month == _selectedMonth
                                        ? AppColors.primaryDark
                                        : AppColors.inkPrimary,
                                  ),
                                ),
                                if (r.isCustomized) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppColors.indigoSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      '수정됨',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.indigoDark,
                                      ),
                                    ),
                                  ),
                                ],
                                if (r.endingInstallmentNames.isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppColors.emeraldSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      '할부종료',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.emeraldDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          DataCell(Text(fmtKRW(r.existingInstallment), style: const TextStyle(fontSize: 12))),
                          DataCell(
                            Text(
                              r.addedInstallment > 0 ? '+${fmtKRW(r.addedInstallment)}' : '-',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: r.addedInstallment > 0 ? FontWeight.w700 : FontWeight.w400,
                                color: r.addedInstallment > 0 ? AppColors.purple : AppColors.inkMuted,
                              ),
                            ),
                          ),
                          DataCell(Text(r.revolvingTotal > 0 ? fmtKRW(r.revolvingTotal) : '-', style: const TextStyle(fontSize: 12))),
                          DataCell(Text(fmtKRW(r.fixedExpense), style: const TextStyle(fontSize: 12))),
                          DataCell(Text(fmtKRW(r.expectedGrocery), style: const TextStyle(fontSize: 12))),
                          DataCell(Text(r.overdraftRepay > 0 ? fmtKRW(r.overdraftRepay) : '-', style: const TextStyle(fontSize: 12))),
                          DataCell(Text(fmtKRW(r.rent), style: const TextStyle(fontSize: 12))),
                          DataCell(
                            Text(
                              fmtKRW(r.cardBillExpected),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          DataCell(
                            Text(
                              fmtKRW(r.totalPayment),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.inkPrimary,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              '${r.remainingAfterPayment >= 0 ? '+' : ''}${fmtKRW(r.remainingAfterPayment)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: r.remainingAfterPayment >= 0
                                    ? AppColors.emeraldDark
                                    : AppColors.roseDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    // Annual Total Row
                    DataRow(
                      color: WidgetStateProperty.all(AppColors.surfaceMuted),
                      cells: [
                        const DataCell(
                          Text('연간 합계', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                        ),
                        DataCell(Text(fmtKRW(stmt.sumExistingInstallment), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        DataCell(Text(stmt.sumAddedInstallment > 0 ? '+${fmtKRW(stmt.sumAddedInstallment)}' : '0원', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.purple))),
                        DataCell(Text(fmtKRW(stmt.sumRevolving), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        DataCell(Text(fmtKRW(stmt.sumFixed), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        DataCell(Text(fmtKRW(stmt.sumGrocery), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        DataCell(Text(fmtKRW(stmt.sumOverdraft), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        DataCell(Text(fmtKRW(stmt.sumRent), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        DataCell(Text(fmtKRW(stmt.sumCardExpected), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                        DataCell(Text(fmtKRW(stmt.sumTotalPayment), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppColors.primaryDark))),
                        DataCell(
                          Text(
                            '${stmt.sumRemaining >= 0 ? '+' : ''}${fmtKRW(stmt.sumRemaining)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: stmt.sumRemaining >= 0
                                  ? AppColors.emeraldDark
                                  : AppColors.roseDark,
                            ),
                          ),
                        ),
                      ],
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

class _EditableAmountField extends StatelessWidget {
  const _EditableAmountField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.helperText,
    required this.onChanged,
    required this.onSubmitted,
    this.hintText,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String helperText;
  final String? hintText;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: TextInputType.number,
      onChanged: (_) => onChanged(),
      onSubmitted: (_) => onSubmitted(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        helperText: helperText,
        helperMaxLines: 2,
        suffixText: '원',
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
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary),
        ),
      ],
    );
  }
}

class _SelectedMonthDetailCard extends StatefulWidget {
  const _SelectedMonthDetailCard({
    super.key,
    required this.row,
    required this.monthlyIncome,
    required this.onSelectMonth,
    required this.onSaveMonthOverrides,
    required this.onResetMonthOverrides,
  });

  final ExpectedStatementMonthRow row;
  final int monthlyIncome;
  final ValueChanged<int> onSelectMonth;
  final Future<void> Function(Map<String, int> fields) onSaveMonthOverrides;
  final Future<void> Function() onResetMonthOverrides;

  @override
  State<_SelectedMonthDetailCard> createState() => _SelectedMonthDetailCardState();
}

class _SelectedMonthDetailCardState extends State<_SelectedMonthDetailCard> {
  bool _editing = false;
  late final TextEditingController _instCtrl;
  late final TextEditingController _revCtrl;
  late final TextEditingController _fixedCtrl;
  late final TextEditingController _groceryCtrl;
  late final TextEditingController _odCtrl;
  late final TextEditingController _rentCtrl;

  @override
  void initState() {
    super.initState();
    _instCtrl = TextEditingController(text: widget.row.existingInstallment.toString());
    _revCtrl = TextEditingController(text: widget.row.revolvingTotal.toString());
    _fixedCtrl = TextEditingController(text: widget.row.fixedExpense.toString());
    _groceryCtrl = TextEditingController(text: widget.row.expectedGrocery.toString());
    _odCtrl = TextEditingController(text: widget.row.overdraftRepay.toString());
    _rentCtrl = TextEditingController(text: widget.row.rent.toString());
  }

  @override
  void dispose() {
    _instCtrl.dispose();
    _revCtrl.dispose();
    _fixedCtrl.dispose();
    _groceryCtrl.dispose();
    _odCtrl.dispose();
    _rentCtrl.dispose();
    super.dispose();
  }

  int _parse(TextEditingController ctrl) {
    final cleaned = ctrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  Future<void> _saveMonth() async {
    await widget.onSaveMonthOverrides({
      'inst': _parse(_instCtrl),
      'revolving': _parse(_revCtrl),
      'fixed': _parse(_fixedCtrl),
      'grocery': _parse(_groceryCtrl),
      'od': _parse(_odCtrl),
      'rent': _parse(_rentCtrl),
    });
    if (mounted) {
      setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    return SectionCard(
      backgroundColor: const Color(0xFFFAFCFF),
      borderColor: AppColors.primary.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.receipt_long_rounded, size: 18, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    '2027년 ${row.month}월 예상 명세서 상세',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  if (row.isCustomized) ...[
                    const SizedBox(width: 6),
                    const PillBadge(
                      text: '개별 수정됨',
                      bg: AppColors.indigoSoft,
                      fg: AppColors.indigoDark,
                    ),
                  ],
                ],
              ),
              Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _editing = !_editing),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: Icon(_editing ? Icons.close : Icons.edit_rounded, size: 14),
                    label: Text(
                      _editing ? '닫기' : '${row.month}월 금액 수정',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (row.isCustomized)
                    TextButton(
                      onPressed: () async {
                        await widget.onResetMonthOverrides();
                        if (mounted) setState(() => _editing = false);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('자동값 복원', style: TextStyle(fontSize: 11.5)),
                    ),
                  IconButton(
                    tooltip: '이전 달',
                    visualDensity: VisualDensity.compact,
                    onPressed: row.month > 1 ? () => widget.onSelectMonth(row.month - 1) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text(
                    '${row.month} / 12월',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    tooltip: '다음 달',
                    visualDensity: VisualDensity.compact,
                    onPressed: row.month < 12 ? () => widget.onSelectMonth(row.month + 1) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ],
          ),
          if (_editing) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '2027년 ${row.month}월 항목별 금액 직접 수정',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ResponsiveGrid(
                    mobileCols: 2,
                    tabletCols: 3,
                    desktopCols: 3,
                    children: [
                      _MonthEditBox(label: '기존 할부', controller: _instCtrl),
                      _MonthEditBox(label: '리볼빙', controller: _revCtrl),
                      _MonthEditBox(label: '고정지출', controller: _fixedCtrl),
                      _MonthEditBox(label: '예상 장보기', controller: _groceryCtrl),
                      _MonthEditBox(label: '마통 이자·상환', controller: _odCtrl),
                      _MonthEditBox(label: '월세', controller: _rentCtrl),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        onPressed: _saveMonth,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: Text(
                          '${row.month}월 수정 반영',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () => setState(() => _editing = false),
                        child: const Text('취소', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          ResponsiveGrid(
            mobileCols: 1,
            tabletCols: 3,
            desktopCols: 3,
            children: [
              _MiniSummaryTile(
                title: '카드 예상 결제대금',
                value: fmtKRW(row.cardBillExpected),
                detail: '할부 + 리볼빙 + 고정지출 + 예상 장보기',
                color: AppColors.primaryDark,
              ),
              _MiniSummaryTile(
                title: '비카드 지출 (월세 · 마통)',
                value: fmtKRW(row.nonCardExpected),
                detail: '월세 ${fmtKRW(row.rent)} + 마통 ${fmtKRW(row.overdraftRepay)}',
                color: AppColors.amberDark,
              ),
              _MiniSummaryTile(
                title: '총 예상 결제대금 합계',
                value: fmtKRW(row.totalPayment),
                detail: row.addedInstallment > 0
                    ? '무추가 기준 ${fmtKRW(row.baselineTotalPayment)} (+${fmtKRW(row.addedInstallment)})'
                    : '수입(${fmtMan(widget.monthlyIncome)}) 대비 ${row.remainingAfterPayment >= 0 ? '+' : ''}${fmtKRW(row.remainingAfterPayment)}',
                color: AppColors.inkPrimary,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _CardIssuerBreakdownSection(
            month: row.month,
            cardBillExpected: row.cardBillExpected,
            cardBreakdowns: row.cardBreakdowns,
            unassignedCardAmount: row.unassignedCardAmount,
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 8),
          _BreakdownRow(
            label: '기존 할부 (${row.existingInstallmentDetails.length}건)',
            amount: row.existingInstallment,
            dotColor: AppColors.primary,
          ),
          for (final item in row.existingInstallmentDetails)
            _SubBreakdownRow(name: item.name, detail: item.detail, amount: item.amount),
          if (row.addedInstallmentDetails.isNotEmpty) ...[
            const SizedBox(height: 4),
            _BreakdownRow(
              label: '추가 할부 시뮬레이션 (${row.addedInstallmentDetails.length}건)',
              amount: row.addedInstallment,
              dotColor: AppColors.purple,
            ),
            for (final item in row.addedInstallmentDetails)
              _SubBreakdownRow(name: item.name, detail: item.detail, amount: item.amount),
          ],
          const SizedBox(height: 4),
          _BreakdownRow(
            label: row.revolvingPrincipal > 0
                ? '리볼빙 (이자 ${fmtKRW(row.revolvingInterest)} + 원금 ${fmtKRW(row.revolvingPrincipal)} · 잔액 ${fmtMan(row.revolvingEndBalance)})'
                : '리볼빙 예상 이자',
            amount: row.revolvingTotal,
            dotColor: AppColors.rose,
          ),
          _BreakdownRow(label: '고정지출 (월세 제외)', amount: row.fixedExpense, dotColor: AppColors.indigo),
          _BreakdownRow(label: '예상 장보기', amount: row.expectedGrocery, dotColor: AppColors.emerald),
          _BreakdownRow(label: '마통 이자·상환', amount: row.overdraftRepay, dotColor: AppColors.amber),
          _BreakdownRow(label: '월세', amount: row.rent, dotColor: AppColors.slate),
        ],
      ),
    );
  }
}

class _CardIssuerBreakdownSection extends StatelessWidget {
  const _CardIssuerBreakdownSection({
    required this.month,
    required this.cardBillExpected,
    required this.cardBreakdowns,
    required this.unassignedCardAmount,
  });

  final int month;
  final int cardBillExpected;
  final List<CardIssuerMonthlyBreakdown> cardBreakdowns;
  final int unassignedCardAmount;

  static (Color accent, Color softBg) _brandColors(String issuer) {
    return switch (issuer) {
      '국민카드' => (const Color(0xFFB45309), const Color(0xFFFFFBEB)),
      '삼성카드' => (const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
      '현대카드' => (const Color(0xFF111827), const Color(0xFFF1F5F9)),
      '롯데카드' => (const Color(0xFFBE123C), const Color(0xFFFFF1F2)),
      _ => (AppColors.indigoDark, AppColors.indigoSoft),
    };
  }

  static String _composeDetail(CardIssuerMonthlyBreakdown c) {
    if (c.total <= 0) return '청구 예정 없음';
    final parts = <String>[];
    final instTotal = c.existingInstallment + c.addedInstallment;
    if (instTotal > 0) parts.add('할부 ${fmtMan(instTotal)}');
    if (c.revolving > 0) parts.add('리볼빙 ${fmtMan(c.revolving)}');
    if (c.fixedExpense > 0) parts.add('고정 ${fmtMan(c.fixedExpense)}');
    if (c.expectedGrocery > 0) parts.add('장보기 ${fmtMan(c.expectedGrocery)}');
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final majorCards = cardBreakdowns.where((c) => c.isMajor).toList();
    final otherCards = cardBreakdowns.where((c) => !c.isMajor && c.total > 0).toList();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.credit_card_rounded, size: 16, color: AppColors.primaryDark),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$month월 카드사별 예상 청구금액 (국민 · 삼성 · 현대 · 롯데)',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '합계 ${fmtKRW(cardBillExpected)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '업로드된 명세서의 카드사별 할부·리볼빙·정기결제·장보기 비중을 기준으로 자동 집계됩니다.',
            style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
          ),
          const SizedBox(height: 10),
          ResponsiveGrid(
            mobileCols: 2,
            tabletCols: 4,
            desktopCols: 4,
            children: [
              for (final card in majorCards)
                _CardIssuerTile(
                  card: card,
                  cardBillExpected: cardBillExpected,
                  accent: _brandColors(card.issuer).$1,
                  softBg: _brandColors(card.issuer).$2,
                  detail: _composeDetail(card),
                ),
            ],
          ),
          if (otherCards.isNotEmpty || unassignedCardAmount > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final other in otherCards)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '${other.issuer}: ${fmtKRW(other.total)} (${_composeDetail(other)})',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                  ),
                if (unassignedCardAmount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '카드 미지정 (공통 고정·장보기): ${fmtKRW(unassignedCardAmount)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CardIssuerTile extends StatelessWidget {
  const _CardIssuerTile({
    required this.card,
    required this.cardBillExpected,
    required this.accent,
    required this.softBg,
    required this.detail,
  });

  final CardIssuerMonthlyBreakdown card;
  final int cardBillExpected;
  final Color accent;
  final Color softBg;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final pct = cardBillExpected > 0 ? ((card.total / cardBillExpected) * 100).round() : 0;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: card.total > 0 ? softBg : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: card.total > 0 ? accent.withValues(alpha: 0.35) : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  card.issuer,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: card.total > 0 ? accent : AppColors.inkSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (card.total > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$pct%',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              fmtKRW(card.total),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: card.total > 0 ? AppColors.inkPrimary : AppColors.inkMuted,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            detail,
            style: const TextStyle(fontSize: 10.5, color: AppColors.inkSecondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (card.uploadedBillTotal > 0) ...[
            const SizedBox(height: 4),
            Text(
              '업로드 합계(일시불 포함): ${fmtKRW(card.uploadedBillTotal)}',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.inkMuted,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthEditBox extends StatelessWidget {
  const _MonthEditBox({required this.label, required this.controller});

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        suffixText: '원',
      ),
    );
  }
}

class _MiniSummaryTile extends StatelessWidget {
  const _MiniSummaryTile({
    required this.title,
    required this.value,
    required this.detail,
    required this.color,
  });

  final String title;
  final String value;
  final String detail;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
          ),
          const SizedBox(height: 2),
          Text(detail, style: const TextStyle(fontSize: 11, color: AppColors.inkSecondary)),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.amount,
    required this.dotColor,
  });

  final String label;
  final int amount;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
          Text(
            fmtKRW(amount),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _SubBreakdownRow extends StatelessWidget {
  const _SubBreakdownRow({
    required this.name,
    required this.detail,
    required this.amount,
  });

  final String name;
  final String detail;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 18, top: 2, bottom: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '↳ $name · $detail',
              style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            fmtKRW(amount),
            style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

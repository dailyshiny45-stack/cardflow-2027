import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/categories.dart';
import '../models/card_transaction.dart';
import '../models/deposit_record.dart';
import '../models/fixed_expense_item.dart';
import '../models/planned_installment.dart';
import '../models/planner_config.dart';
import '../models/sync_envelope.dart';
import '../services/local_storage_service.dart';

final localStorageServiceProvider = Provider<LocalStorageService>((ref) {
  throw UnimplementedError('localStorageServiceProvider must be overridden in main()');
});

class UploadStatusReport {
  const UploadStatusReport({
    required this.succeeded,
    required this.failed,
    required this.isTruncated,
  });

  final List<UploadedFileSuccess> succeeded;
  final List<UploadedFileFailure> failed;
  final bool isTruncated;
}

class UploadedFileSuccess {
  const UploadedFileSuccess({required this.name, required this.count});
  final String name;
  final int count;
}

class UploadedFileFailure {
  const UploadedFileFailure({required this.name, required this.reason});
  final String name;
  final String reason;
}

class CardFlowAppState {
  const CardFlowAppState({
    required this.envelope,
    this.activeTabIndex = 0,
    this.lastLocalSavedAt,
    this.uploadReport,
    this.lastToast,
  });

  final SyncEnvelope envelope;
  final int activeTabIndex;
  final DateTime? lastLocalSavedAt;
  final UploadStatusReport? uploadReport;
  final String? lastToast;

  List<CardTransaction> get transactions => envelope.transactions;
  List<FixedExpenseItem> get fixedExpenses => envelope.fixedExpenses;
  List<DepositRecord> get deposits => envelope.deposits;
  PlannerConfig get config => envelope.plannerConfig;
  String get sourceName => envelope.sourceName;
  bool get isSample => envelope.isSample;

  CardFlowAppState copyWith({
    SyncEnvelope? envelope,
    int? activeTabIndex,
    DateTime? lastLocalSavedAt,
    UploadStatusReport? uploadReport,
    bool clearUploadReport = false,
    String? lastToast,
  }) {
    return CardFlowAppState(
      envelope: envelope ?? this.envelope,
      activeTabIndex: activeTabIndex ?? this.activeTabIndex,
      lastLocalSavedAt: lastLocalSavedAt ?? this.lastLocalSavedAt,
      uploadReport: clearUploadReport ? null : (uploadReport ?? this.uploadReport),
      lastToast: lastToast ?? this.lastToast,
    );
  }
}

class CardFlowNotifier extends StateNotifier<CardFlowAppState> {
  CardFlowNotifier(this._storage, SyncEnvelope initial)
      : super(CardFlowAppState(envelope: initial));

  final LocalStorageService _storage;
  final _uuid = const Uuid();
  void Function(SyncEnvelope envelope)? onLocalMutation;

  void setActiveTab(int index) {
    state = state.copyWith(activeTabIndex: index);
  }

  void dismissUploadReport() {
    state = state.copyWith(clearUploadReport: true);
  }

  Future<void> _commit(
    SyncEnvelope nextEnvelope, {
    UploadStatusReport? uploadReport,
    bool clearUploadReport = false,
    String? toast,
    bool triggerCloudPush = true,
  }) async {
    final now = DateTime.now();
    final bumped = nextEnvelope.copyWith(
      revision: nextEnvelope.revision + 1,
      updatedAt: now.toUtc(),
    );
    state = state.copyWith(
      envelope: bumped,
      lastLocalSavedAt: now,
      uploadReport: uploadReport,
      clearUploadReport: clearUploadReport,
      lastToast: toast,
    );
    await _storage.saveEnvelope(bumped);
    if (triggerCloudPush) {
      onLocalMutation?.call(bumped);
    }
  }

  /// Apply an envelope pulled from iCloud or OneDrive via CRDT merge.
  Future<SyncEnvelope> mergeRemoteEnvelope(SyncEnvelope remote) async {
    final merged = state.envelope.mergeWith(remote);
    final now = DateTime.now();
    state = state.copyWith(
      envelope: merged,
      lastLocalSavedAt: now,
    );
    await _storage.saveEnvelope(merged);
    return merged;
  }

  Future<void> loadSampleData() async {
    final sample = defaultSampleTransactions();
    await _commit(
      state.envelope.copyWith(
        transactions: sample,
        isSample: true,
        sourceName: '샘플 데이터 (2026.12)',
        plannerConfig: state.config.copyWith(cutRecurringIds: const []),
      ),
      clearUploadReport: true,
      toast: '테스트용 2026년 12월 샘플 데이터를 불러왔습니다.',
    );
  }

  Future<void> clearAllTransactions() async {
    final now = DateTime.now().toUtc();
    final deleted = Map<String, DateTime>.from(state.envelope.deletedTxIds);
    for (final tx in state.transactions) {
      deleted[tx.id] = now;
    }
    await _commit(
      state.envelope.copyWith(
        transactions: const [],
        isSample: false,
        sourceName: '데이터 없음 (엑셀을 올려주세요)',
        plannerConfig: state.config.copyWith(cutRecurringIds: const []),
        deletedTxIds: deleted,
      ),
      clearUploadReport: true,
      toast: '모든 카드 이용내역을 초기화했습니다.',
    );
  }

  Future<void> replaceTransactionsFromUpload({
    required List<CardTransaction> combined,
    required String sourceName,
    required UploadStatusReport report,
  }) async {
    await _commit(
      state.envelope.copyWith(
        transactions: combined,
        isSample: false,
        sourceName: sourceName,
        plannerConfig: state.config.copyWith(cutRecurringIds: const []),
      ),
      uploadReport: report,
      toast: '${report.succeeded.length}개 파일 분석 완료! 총 ${combined.length}건이 통합 반영되었습니다.',
    );
  }

  Future<void> setUploadReportOnly(UploadStatusReport report) async {
    state = state.copyWith(uploadReport: report);
  }

  Future<void> addTransaction({
    required String date,
    required String cardName,
    required String merchant,
    required String category,
    required String payType,
    required int amount,
    int instTotal = 1,
    int instCurrent = 1,
    bool isRecurring = false,
  }) async {
    final now = DateTime.now().toUtc();
    final tx = CardTransaction(
      id: _uuid.v4(),
      date: date,
      cardName: cardName.trim().isEmpty ? '내 카드' : cardName.trim(),
      merchant: merchant.trim(),
      category: category,
      brandTag: classifyBrandType(merchant, category),
      payType: payType,
      amount: amount,
      instTotal: payType == '할부' ? instTotal.clamp(2, 36) : 1,
      instCurrent: payType == '할부' ? instCurrent.clamp(1, instTotal.clamp(2, 36)) : 1,
      isRecurring: isRecurring,
      updatedAt: now,
    );
    await _commit(
      state.envelope.copyWith(
        transactions: [tx, ...state.transactions],
        sourceName: state.transactions.isEmpty ? '직접 입력 내역 (1건)' : state.sourceName,
      ),
      toast: "'${tx.merchant}' 내역이 추가되었습니다.",
    );
  }

  Future<void> deleteTransaction(String id) async {
    final now = DateTime.now().toUtc();
    final deleted = Map<String, DateTime>.from(state.envelope.deletedTxIds)..[id] = now;
    final nextTx = state.transactions.where((t) => t.id != id).toList();
    final nextCuts = state.config.cutRecurringIds.where((c) => c != id).toList();
    await _commit(
      state.envelope.copyWith(
        transactions: nextTx,
        plannerConfig: state.config.copyWith(cutRecurringIds: nextCuts),
        deletedTxIds: deleted,
      ),
      toast: '선택한 이용내역을 삭제했습니다.',
    );
  }

  Future<void> updateConfig(PlannerConfig Function(PlannerConfig current) updater) async {
    final nextCfg = updater(state.config).copyWith(updatedAt: DateTime.now().toUtc());
    await _commit(state.envelope.copyWith(plannerConfig: nextCfg));
  }

  Future<void> toggleCutRecurring(String txId) async {
    final current = List<String>.from(state.config.cutRecurringIds);
    if (current.contains(txId)) {
      current.remove(txId);
    } else {
      current.add(txId);
    }
    await updateConfig((c) => c.copyWith(cutRecurringIds: current));
  }

  Future<void> setJanChoiceMode(String mode) async {
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(
          janChoiceMode: mode,
          monthlyOverrides: const {},
        ),
      ),
      toast: '선택지 $mode가 2027년 표와 그래프에 적용되었습니다.',
    );
  }

  Future<void> setMonthlyOverride(int month, String field, int value) async {
    final next = <int, Map<String, int>>{};
    state.config.monthlyOverrides.forEach((k, v) {
      next[k] = Map<String, int>.from(v);
    });
    next.putIfAbsent(month, () => <String, int>{})[field] = value < 0 ? 0 : value;
    await updateConfig((c) => c.copyWith(monthlyOverrides: next));
  }

  Future<void> resetMonthlyOverrides() async {
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(monthlyOverrides: const {}),
      ),
      toast: '1~12월 예상 지출표를 자동 계산값으로 되돌렸습니다.',
    );
  }

  // ===== Planned Extra Installments (Expected Statement Simulator) =====

  Future<void> addPlannedInstallment({
    required String name,
    required int totalAmount,
    required int months,
    required int startMonth,
    String cardName = '기타 카드',
  }) async {
    final item = PlannedInstallment(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? '추가 할부' : name.trim(),
      totalAmount: totalAmount < 0 ? 0 : totalAmount,
      months: months.clamp(2, 36),
      startMonth: startMonth.clamp(1, 12),
      cardName: cardName.trim().isEmpty ? '기타 카드' : cardName.trim(),
      enabled: true,
    );
    final nextList = [...state.config.plannedInstallments, item];
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(plannedInstallments: nextList),
      ),
      toast: "'${item.name}' (${item.cardName} · ${item.startMonth}월 시작 · ${item.months}개월) 할부를 추가했습니다.",
    );
  }

  Future<void> togglePlannedInstallment(String id) async {
    final nextList = state.config.plannedInstallments
        .map((p) => p.id == id ? p.copyWith(enabled: !p.enabled) : p)
        .toList();
    await updateConfig((c) => c.copyWith(plannedInstallments: nextList));
  }

  Future<void> deletePlannedInstallment(String id) async {
    final nextList = state.config.plannedInstallments.where((p) => p.id != id).toList();
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(plannedInstallments: nextList),
      ),
      toast: '추가 할부 항목을 삭제했습니다.',
    );
  }

  Future<void> disableAllPlannedInstallments() async {
    final nextList = state.config.plannedInstallments
        .map((p) => p.copyWith(enabled: false))
        .toList();
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(plannedInstallments: nextList),
      ),
      toast: '모든 추가 할부를 해제해 기본 조건(할부 무추가)으로 전환했습니다.',
    );
  }

  Future<void> clearPlannedInstallments() async {
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(plannedInstallments: const []),
      ),
      toast: '추가 할부 시뮬레이션 항목을 모두 비웠습니다.',
    );
  }

  // ===== Expected Statement Global & Per-Month Overrides =====

  Future<void> applyExpectedStatementDefaults({
    required int monthlyIncome,
    required int monthlyRent,
    required int expectedGroceryMonthly,
    int? expectedFixedMonthlyOverride,
    bool clearFixedOverride = false,
    int? expectedOverdraftMonthlyOverride,
    bool clearOverdraftOverride = false,
    required int revolvingMonthlyPrincipal,
    required double revolvingApr,
  }) async {
    final nextCfg = state.config.copyWith(
      monthlyIncome: monthlyIncome < 0 ? 0 : monthlyIncome,
      monthlyRent: monthlyRent < 0 ? 0 : monthlyRent,
      expectedGroceryMonthly: expectedGroceryMonthly < 0 ? 0 : expectedGroceryMonthly,
      expectedFixedMonthlyOverride:
          expectedFixedMonthlyOverride != null && expectedFixedMonthlyOverride < 0
              ? 0
              : expectedFixedMonthlyOverride,
      clearExpectedFixedMonthlyOverride: clearFixedOverride,
      expectedOverdraftMonthlyOverride:
          expectedOverdraftMonthlyOverride != null && expectedOverdraftMonthlyOverride < 0
              ? 0
              : expectedOverdraftMonthlyOverride,
      clearExpectedOverdraftMonthlyOverride: clearOverdraftOverride,
      revolvingMonthlyPrincipal: revolvingMonthlyPrincipal < 0 ? 0 : revolvingMonthlyPrincipal,
      revolvingApr: revolvingApr.clamp(0.0, 40.0),
    );
    await _commit(
      state.envelope.copyWith(plannerConfig: nextCfg),
      toast: '예상 명세서 기준 금액이 1~12월에 반영되었습니다.',
    );
  }

  Future<void> resetExpectedStatementDefaults() async {
    final nextCfg = state.config.copyWith(
      expectedGroceryMonthly: 0,
      clearExpectedFixedMonthlyOverride: true,
      clearExpectedOverdraftMonthlyOverride: true,
      revolvingMonthlyPrincipal: 0,
    );
    await _commit(
      state.envelope.copyWith(plannerConfig: nextCfg),
      toast: '예상 명세서 기준 금액을 자동 연동값으로 되돌렸습니다.',
    );
  }

  Future<void> setStatementMonthOverrides(int month, Map<String, int> fields) async {
    final next = <int, Map<String, int>>{};
    state.config.statementOverrides.forEach((k, v) {
      next[k] = Map<String, int>.from(v);
    });
    final sanitized = <String, int>{};
    fields.forEach((k, v) {
      sanitized[k] = v < 0 ? 0 : v;
    });
    if (sanitized.isEmpty) {
      next.remove(month);
    } else {
      next[month] = sanitized;
    }
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(statementOverrides: next),
      ),
      toast: '2027년 $month월 예상 명세서 수정 사항이 반영되었습니다.',
    );
  }

  Future<void> clearStatementMonthOverrides(int month) async {
    final next = <int, Map<String, int>>{};
    state.config.statementOverrides.forEach((k, v) {
      if (k != month) next[k] = Map<String, int>.from(v);
    });
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(statementOverrides: next),
      ),
      toast: '2027년 $month월 항목을 자동 계산값으로 되돌렸습니다.',
    );
  }

  Future<void> resetAllStatementOverrides() async {
    await _commit(
      state.envelope.copyWith(
        plannerConfig: state.config.copyWith(statementOverrides: const {}),
      ),
      toast: '1~12월 개별 수정 내역을 모두 자동 계산값으로 되돌렸습니다.',
    );
  }

  // ===== Fixed Expenses =====

  Future<int> syncFixedFromCardTransactions() async {
    final recs = state.transactions
        .where(
          (t) =>
              (t.isRecurring || t.category == '공과금/통신' || t.category == '구독/정기결제') &&
              t.payType != '리볼빙',
        )
        .toList();
    if (recs.isEmpty) return 0;

    final now = DateTime.now().toUtc();
    final items = recs
        .map(
          (t) => FixedExpenseItem(
            id: _uuid.v4(),
            category: classifyFixedCategory(t.merchant, t.category),
            name: t.merchant,
            amount: t.amount,
            updatedAt: now,
          ),
        )
        .toList();

    await _commit(
      state.envelope.copyWith(fixedExpenses: items),
      toast: '카드 명세서에서 고정지출 ${items.length}건을 불러왔습니다.',
    );
    return items.length;
  }

  Future<void> addFixedExpense({
    required String category,
    required String name,
    required int amount,
  }) async {
    final item = FixedExpenseItem(
      id: _uuid.v4(),
      category: category,
      name: name.trim(),
      amount: amount,
      updatedAt: DateTime.now().toUtc(),
    );
    await _commit(
      state.envelope.copyWith(fixedExpenses: [...state.fixedExpenses, item]),
      toast: "고정지출 '${item.name}' 항목을 추가했습니다.",
    );
  }

  Future<void> updateFixedExpense(FixedExpenseItem updated) async {
    final next = state.fixedExpenses
        .map((e) => e.id == updated.id ? updated.copyWith(updatedAt: DateTime.now().toUtc()) : e)
        .toList();
    await _commit(state.envelope.copyWith(fixedExpenses: next));
  }

  Future<void> deleteFixedExpense(String id) async {
    final now = DateTime.now().toUtc();
    final deleted = Map<String, DateTime>.from(state.envelope.deletedFixedIds)..[id] = now;
    await _commit(
      state.envelope.copyWith(
        fixedExpenses: state.fixedExpenses.where((e) => e.id != id).toList(),
        deletedFixedIds: deleted,
      ),
      toast: '고정지출 항목을 삭제했습니다.',
    );
  }

  Future<void> clearFixedExpenses() async {
    final now = DateTime.now().toUtc();
    final deleted = Map<String, DateTime>.from(state.envelope.deletedFixedIds);
    for (final item in state.fixedExpenses) {
      deleted[item.id] = now;
    }
    await _commit(
      state.envelope.copyWith(fixedExpenses: const [], deletedFixedIds: deleted),
      toast: '월 고정지출 항목을 초기화했습니다.',
    );
  }

  // ===== Bank Deposits =====

  Future<void> prependDeposits(List<DepositRecord> records) async {
    if (records.isEmpty) return;
    await _commit(
      state.envelope.copyWith(deposits: [...records, ...state.deposits]),
      toast: '통장 입금 내역 ${records.length}건을 불러왔습니다.',
    );
  }

  Future<void> addDeposit({
    required String date,
    required String payerName,
    required int amount,
    required String status,
    String memo = '',
  }) async {
    final record = DepositRecord(
      id: _uuid.v4(),
      date: date,
      payerName: payerName.trim(),
      amount: amount,
      status: status == 'unpaid' ? 'unpaid' : 'paid',
      memo: memo.trim(),
      updatedAt: DateTime.now().toUtc(),
    );
    await _commit(
      state.envelope.copyWith(deposits: [record, ...state.deposits]),
      toast: "'${record.payerName}' 입금 내역을 추가했습니다.",
    );
  }

  Future<void> toggleDepositStatus(String id) async {
    final now = DateTime.now().toUtc();
    String? changedLabel;
    String? payer;
    final next = state.deposits.map((item) {
      if (item.id != id) return item;
      final nextStatus = item.isPaid ? 'unpaid' : 'paid';
      payer = item.payerName;
      changedLabel = nextStatus == 'paid' ? '입금완료' : '미입금';
      return item.copyWith(status: nextStatus, updatedAt: now);
    }).toList();
    await _commit(
      state.envelope.copyWith(deposits: next),
      toast: payer != null ? "'$payer' 상태를 $changedLabel로 변경했습니다." : null,
    );
  }

  Future<void> deleteDeposit(String id) async {
    final now = DateTime.now().toUtc();
    final deleted = Map<String, DateTime>.from(state.envelope.deletedDepositIds)..[id] = now;
    await _commit(
      state.envelope.copyWith(
        deposits: state.deposits.where((e) => e.id != id).toList(),
        deletedDepositIds: deleted,
      ),
      toast: '입금 내역을 삭제했습니다.',
    );
  }

  Future<void> clearDeposits() async {
    final now = DateTime.now().toUtc();
    final deleted = Map<String, DateTime>.from(state.envelope.deletedDepositIds);
    for (final item in state.deposits) {
      deleted[item.id] = now;
    }
    await _commit(
      state.envelope.copyWith(deposits: const [], deletedDepositIds: deleted),
      toast: '통장 입금 내역을 모두 초기화했습니다.',
    );
  }

  // ===== JSON Backup / Restore =====

  String exportBackupJson() => state.envelope.toPrettyJson();

  Future<bool> importBackupJson(String jsonText) async {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is! Map<String, dynamic>) return false;
      final stateObj = decoded['state'] is Map ? decoded['state'] as Map : decoded;
      if (stateObj['transactions'] is! List) return false;
      final imported = SyncEnvelope.fromJson(
        decoded,
        fallbackDeviceId: state.envelope.deviceId,
        fallbackDeviceName: state.envelope.deviceName,
      );
      await _commit(
        imported.copyWith(
          deviceId: state.envelope.deviceId,
          deviceName: state.envelope.deviceName,
        ),
        toast: '백업 파일에서 데이터를 성공적으로 복원했습니다.',
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

final initialEnvelopeProvider = Provider<SyncEnvelope>((ref) {
  return SyncEnvelope.empty(deviceId: 'init', deviceName: 'Device');
});

final cardFlowProvider = StateNotifierProvider<CardFlowNotifier, CardFlowAppState>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  final initial = ref.watch(initialEnvelopeProvider);
  return CardFlowNotifier(storage, initial);
});

import 'dart:convert';
import 'dart:math' as math;

import 'card_transaction.dart';
import 'deposit_record.dart';
import 'fixed_expense_item.dart';
import 'planner_config.dart';

/// Cross-device sync envelope shared across iPhone, iPad, and Windows
/// via iCloud Drive, OneDrive (Microsoft Graph / local folder), and JSON backup.
class SyncEnvelope {
  const SyncEnvelope({
    this.schemaVersion = 2,
    required this.revision,
    required this.updatedAt,
    required this.deviceId,
    required this.deviceName,
    required this.sourceName,
    required this.isSample,
    required this.transactions,
    required this.fixedExpenses,
    required this.deposits,
    required this.plannerConfig,
    this.deletedTxIds = const {},
    this.deletedFixedIds = const {},
    this.deletedDepositIds = const {},
  });

  final int schemaVersion;
  final int revision;
  final DateTime updatedAt;
  final String deviceId;
  final String deviceName;
  final String sourceName;
  final bool isSample;
  final List<CardTransaction> transactions;
  final List<FixedExpenseItem> fixedExpenses;
  final List<DepositRecord> deposits;
  final PlannerConfig plannerConfig;
  final Map<String, DateTime> deletedTxIds;
  final Map<String, DateTime> deletedFixedIds;
  final Map<String, DateTime> deletedDepositIds;

  factory SyncEnvelope.empty({
    required String deviceId,
    required String deviceName,
  }) {
    return SyncEnvelope(
      revision: 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      deviceId: deviceId,
      deviceName: deviceName,
      sourceName: '데이터 없음 (엑셀을 올려주세요)',
      isSample: false,
      transactions: const [],
      fixedExpenses: const [],
      deposits: const [],
      plannerConfig: PlannerConfig.initial(),
    );
  }

  SyncEnvelope copyWith({
    int? revision,
    DateTime? updatedAt,
    String? deviceId,
    String? deviceName,
    String? sourceName,
    bool? isSample,
    List<CardTransaction>? transactions,
    List<FixedExpenseItem>? fixedExpenses,
    List<DepositRecord>? deposits,
    PlannerConfig? plannerConfig,
    Map<String, DateTime>? deletedTxIds,
    Map<String, DateTime>? deletedFixedIds,
    Map<String, DateTime>? deletedDepositIds,
  }) {
    return SyncEnvelope(
      schemaVersion: schemaVersion,
      revision: revision ?? this.revision,
      updatedAt: updatedAt ?? this.updatedAt,
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      sourceName: sourceName ?? this.sourceName,
      isSample: isSample ?? this.isSample,
      transactions: transactions ?? this.transactions,
      fixedExpenses: fixedExpenses ?? this.fixedExpenses,
      deposits: deposits ?? this.deposits,
      plannerConfig: plannerConfig ?? this.plannerConfig,
      deletedTxIds: deletedTxIds ?? this.deletedTxIds,
      deletedFixedIds: deletedFixedIds ?? this.deletedFixedIds,
      deletedDepositIds: deletedDepositIds ?? this.deletedDepositIds,
    );
  }

  /// Deterministic CRDT-style per-record merge with tombstones so concurrent edits
  /// on iPhone, iPad, and Windows merge cleanly without losing records.
  SyncEnvelope mergeWith(SyncEnvelope remote) {
    final mergedDeletedTx = _mergeTombstones(deletedTxIds, remote.deletedTxIds);
    final mergedDeletedFixed = _mergeTombstones(deletedFixedIds, remote.deletedFixedIds);
    final mergedDeletedDep = _mergeTombstones(deletedDepositIds, remote.deletedDepositIds);

    final mergedTx = _mergeList<CardTransaction>(
      local: transactions,
      remote: remote.transactions,
      tombstones: mergedDeletedTx,
      idOf: (e) => e.id,
      updatedOf: (e) => e.updatedAt,
    );

    final mergedFixed = _mergeList<FixedExpenseItem>(
      local: fixedExpenses,
      remote: remote.fixedExpenses,
      tombstones: mergedDeletedFixed,
      idOf: (e) => e.id,
      updatedOf: (e) => e.updatedAt,
    );

    final mergedDeps = _mergeList<DepositRecord>(
      local: deposits,
      remote: remote.deposits,
      tombstones: mergedDeletedDep,
      idOf: (e) => e.id,
      updatedOf: (e) => e.updatedAt,
    );

    final useRemoteConfig = remote.plannerConfig.updatedAt.isAfter(plannerConfig.updatedAt);
    final useRemoteMeta = remote.updatedAt.isAfter(updatedAt);

    return SyncEnvelope(
      schemaVersion: math.max(schemaVersion, remote.schemaVersion),
      revision: math.max(revision, remote.revision) + 1,
      updatedAt: useRemoteMeta ? remote.updatedAt : updatedAt,
      deviceId: deviceId,
      deviceName: deviceName,
      sourceName: useRemoteMeta ? remote.sourceName : sourceName,
      isSample: useRemoteMeta ? remote.isSample : isSample,
      transactions: mergedTx,
      fixedExpenses: mergedFixed,
      deposits: mergedDeps,
      plannerConfig: useRemoteConfig ? remote.plannerConfig : plannerConfig,
      deletedTxIds: mergedDeletedTx,
      deletedFixedIds: mergedDeletedFixed,
      deletedDepositIds: mergedDeletedDep,
    );
  }

  static Map<String, DateTime> _mergeTombstones(
    Map<String, DateTime> a,
    Map<String, DateTime> b,
  ) {
    final out = Map<String, DateTime>.from(a);
    b.forEach((id, ts) {
      final prev = out[id];
      if (prev == null || ts.isAfter(prev)) {
        out[id] = ts;
      }
    });
    return out;
  }

  static List<T> _mergeList<T>({
    required List<T> local,
    required List<T> remote,
    required Map<String, DateTime> tombstones,
    required String Function(T) idOf,
    required DateTime Function(T) updatedOf,
  }) {
    final byId = <String, T>{};
    for (final item in local) {
      byId[idOf(item)] = item;
    }
    for (final item in remote) {
      final id = idOf(item);
      final existing = byId[id];
      if (existing == null || updatedOf(item).isAfter(updatedOf(existing))) {
        byId[id] = item;
      }
    }
    final result = <T>[];
    byId.forEach((id, item) {
      final deletedAt = tombstones[id];
      if (deletedAt != null && !updatedOf(item).isAfter(deletedAt)) {
        return;
      }
      result.add(item);
    });
    return result;
  }

  Map<String, dynamic> toJson() {
    final cfg = plannerConfig.toJson();
    return {
      'schemaVersion': schemaVersion,
      'revision': revision,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'deviceId': deviceId,
      'deviceName': deviceName,
      // Nested state object also keeps 100% compatibility with CardFlow HTML JSON backups
      'state': {
        ...cfg,
        'sourceName': sourceName,
        'isSample': isSample,
        'transactions': transactions.map((e) => e.toJson()).toList(),
        'fixedExpenses': fixedExpenses.map((e) => e.toJson()).toList(),
        'deposits': deposits.map((e) => e.toJson()).toList(),
      },
      'tombstones': {
        'transactions': deletedTxIds.map((k, v) => MapEntry(k, v.toUtc().toIso8601String())),
        'fixedExpenses': deletedFixedIds.map((k, v) => MapEntry(k, v.toUtc().toIso8601String())),
        'deposits': deletedDepositIds.map((k, v) => MapEntry(k, v.toUtc().toIso8601String())),
      },
    };
  }

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory SyncEnvelope.fromJson(
    Map<String, dynamic> raw, {
    String fallbackDeviceId = 'unknown',
    String fallbackDeviceName = 'Unknown Device',
  }) {
    final stateMap = (raw['state'] is Map<String, dynamic>)
        ? raw['state'] as Map<String, dynamic>
        : (raw['state'] is Map)
            ? Map<String, dynamic>.from(raw['state'] as Map)
            : raw;

    final txList = <CardTransaction>[];
    if (stateMap['transactions'] is List) {
      for (final item in stateMap['transactions'] as List) {
        if (item is Map) {
          txList.add(CardTransaction.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final fixedList = <FixedExpenseItem>[];
    if (stateMap['fixedExpenses'] is List) {
      for (final item in stateMap['fixedExpenses'] as List) {
        if (item is Map) {
          fixedList.add(FixedExpenseItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final depList = <DepositRecord>[];
    if (stateMap['deposits'] is List) {
      for (final item in stateMap['deposits'] as List) {
        if (item is Map) {
          depList.add(DepositRecord.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final tombstones = raw['tombstones'] is Map ? raw['tombstones'] as Map : const {};
    Map<String, DateTime> parseTomb(dynamic map) {
      final out = <String, DateTime>{};
      if (map is Map) {
        map.forEach((k, v) {
          final dt = DateTime.tryParse(v.toString())?.toUtc();
          if (dt != null) out[k.toString()] = dt;
        });
      }
      return out;
    }

    final rawUpdated = raw['updatedAt']?.toString() ?? raw['exportedAt']?.toString();
    final updatedAt = (rawUpdated != null ? DateTime.tryParse(rawUpdated)?.toUtc() : null) ??
        DateTime.now().toUtc();

    return SyncEnvelope(
      schemaVersion: (raw['schemaVersion'] is num) ? (raw['schemaVersion'] as num).round() : 2,
      revision: (raw['revision'] is num) ? (raw['revision'] as num).round() : 1,
      updatedAt: updatedAt,
      deviceId: (raw['deviceId'] ?? fallbackDeviceId).toString(),
      deviceName: (raw['deviceName'] ?? fallbackDeviceName).toString(),
      sourceName: (stateMap['sourceName'] ?? '백업 복원 데이터').toString(),
      isSample: stateMap['isSample'] == true,
      transactions: txList,
      fixedExpenses: fixedList,
      deposits: depList,
      plannerConfig: PlannerConfig.fromJson(stateMap),
      deletedTxIds: parseTomb(tombstones['transactions']),
      deletedFixedIds: parseTomb(tombstones['fixedExpenses']),
      deletedDepositIds: parseTomb(tombstones['deposits']),
    );
  }
}

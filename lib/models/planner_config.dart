import 'planned_installment.dart';

class PlannerConfig {
  const PlannerConfig({
    this.monthlyIncome = 3500000,
    this.monthlyRent = 750000,
    this.extraFixedManual = 0,
    this.expectedGroceryMonthly = 0,
    this.expectedFixedMonthlyOverride,
    this.expectedOverdraftMonthlyOverride,
    this.targetSavings = 800000,
    this.extraTrimPct = 10,
    this.revolvingApr = 17.5,
    this.revolvingMonthlyPrincipal = 0,
    this.windfallAmount = 3500000,
    this.windfallSource = 'overdraft',
    this.overdraftApr = 5.5,
    this.janCardPayRatio = 60,
    this.janCardOverride = 3500000,
    this.janChoiceMode = 'A',
    this.monthlyOverrides = const {},
    this.statementOverrides = const {},
    this.groceryCheckWeekly = true,
    this.groceryCheckDelivery = true,
    this.groceryCheckCard = true,
    this.cutRecurringIds = const [],
    this.plannedInstallments = const [],
    required this.updatedAt,
  });

  final int monthlyIncome;
  final int monthlyRent;
  final int extraFixedManual;
  final int expectedGroceryMonthly;
  final int? expectedFixedMonthlyOverride;
  final int? expectedOverdraftMonthlyOverride;
  final int targetSavings;
  final int extraTrimPct;
  final double revolvingApr;
  final int revolvingMonthlyPrincipal;
  final int windfallAmount;
  final String windfallSource; // 'overdraft' | 'bonus'
  final double overdraftApr;
  final int janCardPayRatio;
  final int janCardOverride;
  final String janChoiceMode; // 'A' | 'B' | 'C'
  final Map<int, Map<String, int>> monthlyOverrides;
  final Map<int, Map<String, int>> statementOverrides;
  final bool groceryCheckWeekly;
  final bool groceryCheckDelivery;
  final bool groceryCheckCard;
  final List<String> cutRecurringIds;
  final List<PlannedInstallment> plannedInstallments;
  final DateTime updatedAt;

  factory PlannerConfig.initial() {
    return PlannerConfig(updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
  }

  PlannerConfig copyWith({
    int? monthlyIncome,
    int? monthlyRent,
    int? extraFixedManual,
    int? expectedGroceryMonthly,
    int? expectedFixedMonthlyOverride,
    bool clearExpectedFixedMonthlyOverride = false,
    int? expectedOverdraftMonthlyOverride,
    bool clearExpectedOverdraftMonthlyOverride = false,
    int? targetSavings,
    int? extraTrimPct,
    double? revolvingApr,
    int? revolvingMonthlyPrincipal,
    int? windfallAmount,
    String? windfallSource,
    double? overdraftApr,
    int? janCardPayRatio,
    int? janCardOverride,
    String? janChoiceMode,
    Map<int, Map<String, int>>? monthlyOverrides,
    Map<int, Map<String, int>>? statementOverrides,
    bool? groceryCheckWeekly,
    bool? groceryCheckDelivery,
    bool? groceryCheckCard,
    List<String>? cutRecurringIds,
    List<PlannedInstallment>? plannedInstallments,
    DateTime? updatedAt,
  }) {
    return PlannerConfig(
      monthlyIncome: monthlyIncome ?? this.monthlyIncome,
      monthlyRent: monthlyRent ?? this.monthlyRent,
      extraFixedManual: extraFixedManual ?? this.extraFixedManual,
      expectedGroceryMonthly: expectedGroceryMonthly ?? this.expectedGroceryMonthly,
      expectedFixedMonthlyOverride: clearExpectedFixedMonthlyOverride
          ? null
          : (expectedFixedMonthlyOverride ?? this.expectedFixedMonthlyOverride),
      expectedOverdraftMonthlyOverride: clearExpectedOverdraftMonthlyOverride
          ? null
          : (expectedOverdraftMonthlyOverride ?? this.expectedOverdraftMonthlyOverride),
      targetSavings: targetSavings ?? this.targetSavings,
      extraTrimPct: extraTrimPct ?? this.extraTrimPct,
      revolvingApr: revolvingApr ?? this.revolvingApr,
      revolvingMonthlyPrincipal: revolvingMonthlyPrincipal ?? this.revolvingMonthlyPrincipal,
      windfallAmount: windfallAmount ?? this.windfallAmount,
      windfallSource: windfallSource ?? this.windfallSource,
      overdraftApr: overdraftApr ?? this.overdraftApr,
      janCardPayRatio: janCardPayRatio ?? this.janCardPayRatio,
      janCardOverride: janCardOverride ?? this.janCardOverride,
      janChoiceMode: janChoiceMode ?? this.janChoiceMode,
      monthlyOverrides: monthlyOverrides ?? this.monthlyOverrides,
      statementOverrides: statementOverrides ?? this.statementOverrides,
      groceryCheckWeekly: groceryCheckWeekly ?? this.groceryCheckWeekly,
      groceryCheckDelivery: groceryCheckDelivery ?? this.groceryCheckDelivery,
      groceryCheckCard: groceryCheckCard ?? this.groceryCheckCard,
      cutRecurringIds: cutRecurringIds ?? this.cutRecurringIds,
      plannedInstallments: plannedInstallments ?? this.plannedInstallments,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    final overridesJson = <String, Map<String, int>>{};
    monthlyOverrides.forEach((month, fields) {
      overridesJson[month.toString()] = Map<String, int>.from(fields);
    });
    final stmtOverridesJson = <String, Map<String, int>>{};
    statementOverrides.forEach((month, fields) {
      stmtOverridesJson[month.toString()] = Map<String, int>.from(fields);
    });
    return {
      'monthlyIncome': monthlyIncome,
      'monthlyRent': monthlyRent,
      'extraFixedManual': extraFixedManual,
      'expectedGroceryMonthly': expectedGroceryMonthly,
      if (expectedFixedMonthlyOverride != null)
        'expectedFixedMonthlyOverride': expectedFixedMonthlyOverride,
      if (expectedOverdraftMonthlyOverride != null)
        'expectedOverdraftMonthlyOverride': expectedOverdraftMonthlyOverride,
      'targetSavings': targetSavings,
      'extraTrimPct': extraTrimPct,
      'revolvingApr': revolvingApr,
      'revolvingMonthlyPrincipal': revolvingMonthlyPrincipal,
      'windfallAmount': windfallAmount,
      'windfallSource': windfallSource,
      'overdraftApr': overdraftApr,
      'janCardPayRatio': janCardPayRatio,
      'janCardOverride': janCardOverride,
      'janChoiceMode': janChoiceMode,
      'monthlyOverrides': overridesJson,
      'statementOverrides': stmtOverridesJson,
      'groceryChecks': {
        'weekly': groceryCheckWeekly,
        'delivery': groceryCheckDelivery,
        'card': groceryCheckCard,
      },
      'cutRecurringIds': cutRecurringIds,
      'plannedInstallments': plannedInstallments.map((e) => e.toJson()).toList(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  static Map<int, Map<String, int>> _parseMonthlyMap(dynamic raw) {
    final out = <int, Map<String, int>>{};
    if (raw is Map) {
      raw.forEach((key, val) {
        final month = int.tryParse(key.toString());
        if (month != null && val is Map) {
          final fieldMap = <String, int>{};
          val.forEach((fk, fv) {
            final parsedVal = fv is num ? fv.round() : int.tryParse(fv.toString());
            if (parsedVal != null) {
              fieldMap[fk.toString()] = parsedVal;
            }
          });
          if (fieldMap.isNotEmpty) {
            out[month] = fieldMap;
          }
        }
      });
    }
    return out;
  }

  factory PlannerConfig.fromJson(Map<String, dynamic> json) {
    final overrides = _parseMonthlyMap(json['monthlyOverrides']);
    final stmtOverrides = _parseMonthlyMap(json['statementOverrides']);

    final checks = json['groceryChecks'];
    final weekly = checks is Map ? (checks['weekly'] ?? true) == true : (json['groceryCheckWeekly'] ?? true) == true;
    final delivery = checks is Map ? (checks['delivery'] ?? true) == true : (json['groceryCheckDelivery'] ?? true) == true;
    final card = checks is Map ? (checks['card'] ?? true) == true : (json['groceryCheckCard'] ?? true) == true;

    final rawCuts = json['cutRecurringIds'];
    final cuts = rawCuts is List ? rawCuts.map((e) => e.toString()).toList() : <String>[];

    final planned = <PlannedInstallment>[];
    final rawPlanned = json['plannedInstallments'];
    if (rawPlanned is List) {
      for (final item in rawPlanned) {
        if (item is Map) {
          planned.add(PlannedInstallment.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final rawUpdated = json['updatedAt']?.toString();

    return PlannerConfig(
      monthlyIncome: _asInt(json['monthlyIncome'], 3500000),
      monthlyRent: _asInt(json['monthlyRent'], 750000),
      extraFixedManual: _asInt(json['extraFixedManual'], 0),
      expectedGroceryMonthly: _asInt(json['expectedGroceryMonthly'], 0),
      expectedFixedMonthlyOverride: _asNullableInt(json['expectedFixedMonthlyOverride']),
      expectedOverdraftMonthlyOverride: _asNullableInt(json['expectedOverdraftMonthlyOverride']),
      targetSavings: _asInt(json['targetSavings'], 800000),
      extraTrimPct: _asInt(json['extraTrimPct'], 10),
      revolvingApr: _asDouble(json['revolvingApr'], 17.5),
      revolvingMonthlyPrincipal: _asInt(json['revolvingMonthlyPrincipal'], 0),
      windfallAmount: _asInt(json['windfallAmount'], 3500000),
      windfallSource: (json['windfallSource'] == 'bonus') ? 'bonus' : 'overdraft',
      overdraftApr: _asDouble(json['overdraftApr'], 5.5),
      janCardPayRatio: _asInt(json['janCardPayRatio'], 60),
      janCardOverride: _asInt(json['janCardOverride'], 3500000),
      janChoiceMode: ['A', 'B', 'C'].contains(json['janChoiceMode'])
          ? json['janChoiceMode'].toString()
          : 'A',
      monthlyOverrides: overrides,
      statementOverrides: stmtOverrides,
      groceryCheckWeekly: weekly,
      groceryCheckDelivery: delivery,
      groceryCheckCard: card,
      cutRecurringIds: cuts,
      plannedInstallments: planned,
      updatedAt: (rawUpdated != null ? DateTime.tryParse(rawUpdated)?.toUtc() : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  static int _asInt(dynamic v, int fallback) {
    if (v is num) return v.round();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  static int? _asNullableInt(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.round();
    return int.tryParse(v.toString());
  }

  static double _asDouble(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? fallback;
  }
}

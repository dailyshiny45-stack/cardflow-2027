import 'planned_installment.dart';

class PlannerConfig {
  const PlannerConfig({
    this.monthlyIncome = 3500000,
    this.monthlyRent = 750000,
    this.extraFixedManual = 0,
    this.expectedGroceryMonthly = 0,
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
    return {
      'monthlyIncome': monthlyIncome,
      'monthlyRent': monthlyRent,
      'extraFixedManual': extraFixedManual,
      'expectedGroceryMonthly': expectedGroceryMonthly,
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

  factory PlannerConfig.fromJson(Map<String, dynamic> json) {
    final overrides = <int, Map<String, int>>{};
    final rawOv = json['monthlyOverrides'];
    if (rawOv is Map) {
      rawOv.forEach((key, val) {
        final month = int.tryParse(key.toString());
        if (month != null && val is Map) {
          final fieldMap = <String, int>{};
          val.forEach((fk, fv) {
            final parsedVal = fv is num ? fv.round() : int.tryParse(fv.toString());
            if (parsedVal != null) {
              fieldMap[fk.toString()] = parsedVal;
            }
          });
          overrides[month] = fieldMap;
        }
      });
    }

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

  static double _asDouble(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? fallback;
  }
}

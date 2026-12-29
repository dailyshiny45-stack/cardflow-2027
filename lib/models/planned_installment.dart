import 'dart:math' as math;

/// Optional hypothetical/new installment item added by the user in the
/// "예상 명세서" (Expected Statement) simulator to test what happens
/// if they add a new installment on top of the "no-new-installments" baseline.
class PlannedInstallment {
  const PlannedInstallment({
    required this.id,
    required this.name,
    required this.totalAmount,
    required this.months,
    required this.startMonth,
    this.cardName = '기타 카드',
    this.enabled = true,
  });

  final String id;
  final String name;
  final int totalAmount;
  final int months; // 2..36
  final int startMonth; // 1..12
  final String cardName;
  final bool enabled;

  /// End month index (can exceed 12 if installment carries into 2028).
  int get endMonth => startMonth + math.max<int>(1, months) - 1;

  /// Approximate equal monthly installment amount for display.
  int get monthlyApprox => (totalAmount / math.max(1, months)).round();

  /// Exact billing amount in 2027 month [month] (1..12).
  /// Remainder from integer division is placed on [startMonth] so the total
  /// across all [months] equals [totalAmount] exactly.
  int amountForMonth(int month) {
    if (!enabled) return 0;
    final mCount = math.max(1, months);
    if (month < startMonth || month >= startMonth + mCount) return 0;
    final base = totalAmount ~/ mCount;
    final rem = totalAmount - (base * mCount);
    return month == startMonth ? base + rem : base;
  }

  /// Total billed during 2027 (months 1..12).
  int get totalIn2027 {
    var sum = 0;
    for (var m = 1; m <= 12; m++) {
      sum += amountForMonth(m);
    }
    return sum;
  }

  PlannedInstallment copyWith({
    String? id,
    String? name,
    int? totalAmount,
    int? months,
    int? startMonth,
    String? cardName,
    bool? enabled,
  }) {
    return PlannedInstallment(
      id: id ?? this.id,
      name: name ?? this.name,
      totalAmount: totalAmount ?? this.totalAmount,
      months: months ?? this.months,
      startMonth: startMonth ?? this.startMonth,
      cardName: cardName ?? this.cardName,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'totalAmount': totalAmount,
        'months': months,
        'startMonth': startMonth,
        'cardName': cardName,
        'enabled': enabled,
      };

  factory PlannedInstallment.fromJson(Map<String, dynamic> json) {
    final total = json['totalAmount'] is num
        ? (json['totalAmount'] as num).round()
        : int.tryParse(json['totalAmount']?.toString() ?? '') ?? 0;
    final m = json['months'] is num
        ? (json['months'] as num).round()
        : int.tryParse(json['months']?.toString() ?? '') ?? 3;
    final start = json['startMonth'] is num
        ? (json['startMonth'] as num).round()
        : int.tryParse(json['startMonth']?.toString() ?? '') ?? 1;
    final rawCard = (json['cardName'] ?? '기타 카드').toString().trim();
    return PlannedInstallment(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '추가 할부').toString(),
      totalAmount: math.max(0, total),
      months: m.clamp(2, 36),
      startMonth: start.clamp(1, 12),
      cardName: rawCard.isEmpty ? '기타 카드' : rawCard,
      enabled: (json['enabled'] ?? true) == true,
    );
  }
}

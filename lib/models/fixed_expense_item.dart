class FixedExpenseItem {
  const FixedExpenseItem({
    required this.id,
    required this.category,
    required this.name,
    required this.amount,
    required this.updatedAt,
  });

  final String id;
  final String category;
  final String name;
  final int amount;
  final DateTime updatedAt;

  FixedExpenseItem copyWith({
    String? id,
    String? category,
    String? name,
    int? amount,
    DateTime? updatedAt,
  }) {
    return FixedExpenseItem(
      id: id ?? this.id,
      category: category ?? this.category,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'category': category,
      'name': name,
      'amount': amount,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory FixedExpenseItem.fromJson(Map<String, dynamic> json) {
    final rawUpdated = json['updatedAt']?.toString();
    return FixedExpenseItem(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      category: (json['category'] ?? '기타 고정지출').toString(),
      name: (json['name'] ?? '').toString(),
      amount: (json['amount'] is num)
          ? (json['amount'] as num).round()
          : int.tryParse(json['amount']?.toString() ?? '0') ?? 0,
      updatedAt: (rawUpdated != null ? DateTime.tryParse(rawUpdated)?.toUtc() : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

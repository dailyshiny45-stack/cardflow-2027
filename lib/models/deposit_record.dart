class DepositRecord {
  const DepositRecord({
    required this.id,
    required this.date,
    required this.payerName,
    required this.amount,
    required this.status,
    this.memo = '',
    required this.updatedAt,
  });

  final String id;
  final String date; // YYYY-MM-DD
  final String payerName;
  final int amount;
  final String status; // 'paid' | 'unpaid'
  final String memo;
  final DateTime updatedAt;

  bool get isPaid => status == 'paid';

  DepositRecord copyWith({
    String? id,
    String? date,
    String? payerName,
    int? amount,
    String? status,
    String? memo,
    DateTime? updatedAt,
  }) {
    return DepositRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      payerName: payerName ?? this.payerName,
      amount: amount ?? this.amount,
      status: status ?? this.status,
      memo: memo ?? this.memo,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date,
      'payerName': payerName,
      'name': payerName, // HTML backup compatibility
      'amount': amount,
      'status': status,
      'memo': memo,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory DepositRecord.fromJson(Map<String, dynamic> json) {
    final rawUpdated = json['updatedAt']?.toString();
    final rawStatus = (json['status'] ?? 'paid').toString();
    return DepositRecord(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      date: (json['date'] ?? '2026-12-29').toString(),
      payerName: (json['payerName'] ?? json['name'] ?? '').toString(),
      amount: (json['amount'] is num)
          ? (json['amount'] as num).round()
          : int.tryParse(json['amount']?.toString() ?? '0') ?? 0,
      status: rawStatus == 'unpaid' ? 'unpaid' : 'paid',
      memo: (json['memo'] ?? '').toString(),
      updatedAt: (rawUpdated != null ? DateTime.tryParse(rawUpdated)?.toUtc() : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

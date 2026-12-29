import '../core/constants/categories.dart';

class CardTransaction {
  const CardTransaction({
    required this.id,
    required this.date,
    required this.cardName,
    required this.merchant,
    required this.category,
    required this.brandTag,
    required this.payType,
    required this.amount,
    this.instTotal = 1,
    this.instCurrent = 1,
    this.isRecurring = false,
    required this.updatedAt,
  });

  final String id;
  final String date; // YYYY-MM-DD
  final String cardName;
  final String merchant;
  final String category;
  final String brandTag; // 넥슨 / 쿠팡 / 배민 / 컬리 / 외식 / 기타
  final String payType; // 일시불 / 할부 / 리볼빙
  final int amount;
  final int instTotal;
  final int instCurrent;
  final bool isRecurring;
  final DateTime updatedAt;

  CardTransaction copyWith({
    String? id,
    String? date,
    String? cardName,
    String? merchant,
    String? category,
    String? brandTag,
    String? payType,
    int? amount,
    int? instTotal,
    int? instCurrent,
    bool? isRecurring,
    DateTime? updatedAt,
  }) {
    final nextMerchant = merchant ?? this.merchant;
    final nextCategory = category ?? this.category;
    return CardTransaction(
      id: id ?? this.id,
      date: date ?? this.date,
      cardName: cardName ?? this.cardName,
      merchant: nextMerchant,
      category: nextCategory,
      brandTag: brandTag ?? classifyBrandType(nextMerchant, nextCategory),
      payType: payType ?? this.payType,
      amount: amount ?? this.amount,
      instTotal: instTotal ?? this.instTotal,
      instCurrent: instCurrent ?? this.instCurrent,
      isRecurring: isRecurring ?? this.isRecurring,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date,
      'cardName': cardName,
      'card': cardName, // HTML backup compatibility
      'merchant': merchant,
      'category': category,
      'brandTag': brandTag,
      'payType': payType,
      'amount': amount,
      'instTotal': instTotal,
      'instCurrent': instCurrent,
      'isRecurring': isRecurring,
      'recurring': isRecurring, // HTML backup compatibility
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory CardTransaction.fromJson(Map<String, dynamic> json) {
    final merchant = (json['merchant'] ?? '').toString();
    final payType = (json['payType'] ?? '일시불').toString();
    final rawCat = (json['category'] ?? '').toString();
    final category = rawCat.isNotEmpty ? rawCat : autoClassifyCategory(merchant, payType);
    final rawBrand = (json['brandTag'] ?? '').toString();
    final brandTag = rawBrand.isNotEmpty ? rawBrand : classifyBrandType(merchant, category);

    final rawRecurring = json['isRecurring'] ?? json['recurring'];
    final recurring = rawRecurring is bool
        ? rawRecurring
        : isLikelyRecurring(merchant, category);

    final rawUpdatedAt = json['updatedAt']?.toString();
    final parsedUpdated = rawUpdatedAt != null
        ? DateTime.tryParse(rawUpdatedAt)?.toUtc()
        : null;

    return CardTransaction(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      date: (json['date'] ?? '2026-12-22').toString(),
      cardName: (json['cardName'] ?? json['card'] ?? '내 카드').toString(),
      merchant: merchant,
      category: category,
      brandTag: brandTag,
      payType: payType,
      amount: (json['amount'] is num)
          ? (json['amount'] as num).round()
          : int.tryParse(json['amount']?.toString() ?? '0') ?? 0,
      instTotal: (json['instTotal'] is num)
          ? (json['instTotal'] as num).round()
          : int.tryParse(json['instTotal']?.toString() ?? '1') ?? 1,
      instCurrent: (json['instCurrent'] is num)
          ? (json['instCurrent'] as num).round()
          : int.tryParse(json['instCurrent']?.toString() ?? '1') ?? 1,
      isRecurring: recurring,
      updatedAt: parsedUpdated ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

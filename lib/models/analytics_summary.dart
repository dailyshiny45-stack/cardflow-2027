import 'card_transaction.dart';

class MerchantStat {
  const MerchantStat({
    required this.name,
    required this.count,
    required this.total,
    required this.category,
  });

  final String name;
  final int count;
  final int total;
  final String category;
}

class ActiveInstallment {
  const ActiveInstallment({
    required this.tx,
    required this.totalM,
    required this.currM,
    required this.remMonths,
    required this.remAmount,
  });

  final CardTransaction tx;
  final int totalM;
  final int currM;
  final int remMonths;
  final int remAmount;
}

class MonthlyInstallmentForecast {
  const MonthlyInstallmentForecast({
    required this.month,
    required this.label,
    required this.amount,
    required this.savedVsDec,
    required this.endingNames,
    required this.activeBrandTags,
  });

  final int month; // 1..12
  final String label; // 2027.01 .. 2027.12
  final int amount;
  final int savedVsDec;
  final List<String> endingNames;
  final List<String> activeBrandTags;
}

class BrandStat {
  const BrandStat({
    required this.key,
    required this.label,
    required this.sum,
    required this.count,
  });

  final String key;
  final String label;
  final int sum;
  final int count;
}

class MonthlyPlanRow {
  const MonthlyPlanRow({
    required this.month,
    required this.label,
    required this.rent,
    required this.fixedExRent,
    required this.inst,
    required this.grocery,
    required this.od,
    required this.odExpense,
    required this.totalExp,
    required this.left,
  });

  final int month;
  final String label;
  final int rent;
  final int fixedExRent;
  final int inst;
  final int grocery;
  final int od;
  final int odExpense;
  final int totalExp;
  final int left;
}

class JanChoiceSummary {
  const JanChoiceSummary({
    required this.mode,
    required this.title,
    required this.badge,
    required this.desc,
    required this.janOdDraw,
    required this.monthlyRepay,
  });

  final String mode; // A, B, C
  final String title;
  final String badge;
  final String desc;
  final int janOdDraw;
  final int monthlyRepay;
}

class FebDecSavingRow {
  const FebDecSavingRow({
    required this.month,
    required this.label,
    required this.inst,
    required this.save,
    required this.cum,
  });

  final int month;
  final String label;
  final int inst;
  final int save;
  final int cum;
}

class AnalyticsSummary {
  const AnalyticsSummary({
    required this.lumpsum,
    required this.instCurrentMonth,
    required this.instRemainingTotal,
    required this.revolvingTotal,
    required this.totalBillDec,
    required this.monthlyRevInterest,
    required this.catTotals,
    required this.cardTotals,
    required this.merchantTop5,
    required this.installments,
    required this.monthly2027Inst,
    required this.inst2027Total,
    required this.lastActiveMonth,
    required this.groceryTxs,
    required this.groceryTotal,
    required this.diningTotal,
    required this.saveWeekly,
    required this.saveDelivery,
    required this.saveMartCard,
    required this.groceryMonthlySave,
    required this.recurringItems,
    required this.recurringTotal,
    required this.recurringCutMonthly,
    required this.brandStats,
    required this.brandGrandTotal,
  });

  final int lumpsum;
  final int instCurrentMonth;
  final int instRemainingTotal;
  final int revolvingTotal;
  final int totalBillDec;
  final int monthlyRevInterest;
  final Map<String, int> catTotals;
  final Map<String, int> cardTotals;
  final List<MerchantStat> merchantTop5;
  final List<ActiveInstallment> installments;
  final List<MonthlyInstallmentForecast> monthly2027Inst;
  final int inst2027Total;
  final int lastActiveMonth;
  final List<CardTransaction> groceryTxs;
  final int groceryTotal;
  final int diningTotal;
  final int saveWeekly;
  final int saveDelivery;
  final int saveMartCard;
  final int groceryMonthlySave;
  final List<CardTransaction> recurringItems;
  final int recurringTotal;
  final int recurringCutMonthly;
  final List<BrandStat> brandStats;
  final int brandGrandTotal;
}

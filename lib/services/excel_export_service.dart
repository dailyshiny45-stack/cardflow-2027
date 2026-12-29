import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../core/constants/categories.dart';
import '../models/analytics_summary.dart';
import '../models/card_transaction.dart';

class ExcelExportService {
  /// Builds the 3-sheet CardFlow 2027 analysis report: [이용내역], [2027_할부예측], [카테고리통계].
  static Uint8List buildAnalysisReportXlsx({
    required List<CardTransaction> transactions,
    required AnalyticsSummary analytics,
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';

    // Sheet 1: 이용내역
    final txSheet = excel['이용내역'];
    txSheet.appendRow([
      TextCellValue('이용일'),
      TextCellValue('카드명'),
      TextCellValue('가맹점명'),
      TextCellValue('카테고리'),
      TextCellValue('결제구분'),
      TextCellValue('당월청구금액'),
      TextCellValue('총할부개월'),
      TextCellValue('현재회차'),
      TextCellValue('정기지출'),
    ]);
    for (final t in transactions) {
      txSheet.appendRow([
        TextCellValue(t.date),
        TextCellValue(t.cardName),
        TextCellValue(t.merchant),
        TextCellValue(t.category),
        TextCellValue(t.payType),
        IntCellValue(t.amount),
        IntCellValue(t.instTotal),
        IntCellValue(t.instCurrent),
        TextCellValue(t.isRecurring ? 'Y' : 'N'),
      ]);
    }

    // Sheet 2: 2027_할부예측
    final instSheet = excel['2027_할부예측'];
    instSheet.appendRow([
      TextCellValue('청구월'),
      TextCellValue('예상할부청구액'),
      TextCellValue('전월대비절감여유분'),
      TextCellValue('종료할부항목'),
    ]);
    for (final m in analytics.monthly2027Inst) {
      instSheet.appendRow([
        TextCellValue(m.label),
        IntCellValue(m.amount),
        IntCellValue(m.savedVsDec),
        TextCellValue(m.endingNames.join(', ')),
      ]);
    }

    // Sheet 3: 카테고리통계
    final catSheet = excel['카테고리통계'];
    catSheet.appendRow([
      TextCellValue('카테고리'),
      TextCellValue('월지출액'),
    ]);
    analytics.catTotals.forEach((cat, amount) {
      catSheet.appendRow([
        TextCellValue(cat),
        IntCellValue(amount),
      ]);
    });

    if (defaultSheet != '이용내역') {
      excel.delete(defaultSheet);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  /// Builds a sample Korean card statement Excel (.xlsx) matching CardFlow format.
  static Uint8List buildSampleStatementXlsx() {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    final sheet = excel['카드이용내역'];

    sheet.appendRow([
      TextCellValue('이용일'),
      TextCellValue('카드명'),
      TextCellValue('가맹점명'),
      TextCellValue('카테고리'),
      TextCellValue('결제구분'),
      TextCellValue('당월청구금액'),
      TextCellValue('총할부개월'),
      TextCellValue('현재회차'),
      TextCellValue('정기지출여부'),
    ]);

    for (final t in defaultSampleTransactions()) {
      sheet.appendRow([
        TextCellValue(t.date),
        TextCellValue(t.cardName),
        TextCellValue(t.merchant),
        TextCellValue(t.category),
        TextCellValue(t.payType),
        IntCellValue(t.amount),
        IntCellValue(t.instTotal),
        IntCellValue(t.instCurrent),
        TextCellValue(t.isRecurring ? 'Y' : 'N'),
      ]);
    }

    if (defaultSheet != '카드이용내역') {
      excel.delete(defaultSheet);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }
}

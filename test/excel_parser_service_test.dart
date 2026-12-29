import 'dart:convert';
import 'dart:typed_data';

import 'package:cardflow_2027/core/constants/categories.dart';
import 'package:cardflow_2027/models/planner_config.dart';
import 'package:cardflow_2027/services/analytics_service.dart';
import 'package:cardflow_2027/services/excel_export_service.dart';
import 'package:cardflow_2027/services/excel_parser_service.dart';
import 'package:cp949_codec/cp949_codec.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 2: Korean Excel/CSV Parser & Export Service', () {
    test('Detects header within top 30 rows, skips summary rows, parses serial dates & installments', () {
      final xl = Excel.createExcel();
      final s1 = xl['안내'];
      s1.appendRow([TextCellValue('신한카드 2026년 12월 이용대금명세서 안내')]);

      final s2 = xl['이용내역'];
      for (var i = 0; i < 6; i++) {
        s2.appendRow([TextCellValue('상단 안내문구 행 $i')]);
      }
      s2.appendRow([
        TextCellValue('이용일자'),
        TextCellValue('이용카드'),
        TextCellValue('이용가맹점'),
        TextCellValue('결제구분'),
        TextCellValue('당월청구금액'),
        TextCellValue('할부개월'),
        TextCellValue('결제회차'),
      ]);
      // Excel serial date 46378 -> 2026-12-22
      s2.appendRow([
        IntCellValue(46378),
        TextCellValue('신한카드'),
        TextCellValue('넥슨코리아 캐시'),
        TextCellValue('할부'),
        IntCellValue(120000),
        IntCellValue(6),
        IntCellValue(2),
      ]);
      s2.appendRow([
        TextCellValue('2026.12.23'),
        TextCellValue('신한카드'),
        TextCellValue('마켓컬리'),
        TextCellValue('일시불'),
        TextCellValue('54,000원'),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      s2.appendRow([
        TextCellValue('2026-12-24'),
        TextCellValue('신한카드'),
        TextCellValue('리볼빙 이월잔액'),
        TextCellValue('리볼빙'),
        IntCellValue(900000),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      // Summary row that MUST be excluded
      s2.appendRow([
        TextCellValue('합계'),
        TextCellValue(''),
        TextCellValue('총 합계'),
        TextCellValue(''),
        IntCellValue(1074000),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      xl.delete('Sheet1');

      final bytes = Uint8List.fromList(xl.encode()!);
      final result = ExcelParserService.parseSingleCardFile(
        RawUploadFile(name: 'shinhan_dec.xlsx', bytes: bytes),
      );

      expect(result.error, isNull);
      expect(result.items.length, 3);
      expect(result.items[0].date, '2026-12-22');
      expect(result.items[0].brandTag, '넥슨');
      expect(result.items[0].payType, '할부');
      expect(result.items[0].instTotal, 6);
      expect(result.items[0].instCurrent, 2);

      expect(result.items[1].merchant, '마켓컬리');
      expect(result.items[1].brandTag, '컬리');
      expect(result.items[1].category, '장보기/마트');
      expect(result.items[1].amount, 54000);

      expect(result.items[2].payType, '리볼빙');
      expect(result.items[2].category, '리볼빙/금융');
    });

    test('Decodes EUC-KR / CP949 CSV files properly', () {
      const csvText = '이용일,카드명,가맹점명,결제구분,당월청구금액\n'
          '2026-12-10,삼성카드,배달의민족,일시불,38000\n'
          '2026-12-11,삼성카드,쿠팡 로켓배송,할부 3/6,45000\n'
          '합계,,,,83000\n';
      final eucKrBytes = Uint8List.fromList(cp949.encode(csvText));

      final result = ExcelParserService.parseSingleCardFile(
        RawUploadFile(name: 'samsung_euckr.csv', bytes: eucKrBytes),
      );

      expect(result.error, isNull);
      expect(result.items.length, 2);
      expect(result.items[0].merchant, '배달의민족');
      expect(result.items[0].brandTag, '배민');
      expect(result.items[1].payType, '할부');
      expect(result.items[1].instCurrent, 3);
      expect(result.items[1].instTotal, 6);
      expect(result.items[1].brandTag, '쿠팡');
    });

    test('Parses Korean card issuer HTML-table disguised .xls file', () {
      const htmlXls = '''
      <html><body>
      <table>
        <tr><th>승인일자</th><th>가맹점명</th><th>결제방법</th><th>승인금액</th></tr>
        <tr><td>2026.12.15</td><td>스타벅스 강남점</td><td>일시불</td><td>12,500</td></tr>
        <tr><td>합계</td><td></td><td></td><td>12,500</td></tr>
      </table>
      </body></html>
      ''';
      final bytes = Uint8List.fromList(utf8.encode(htmlXls));
      final result = ExcelParserService.parseSingleCardFile(
        RawUploadFile(name: 'kb_card.xls', bytes: bytes),
      );

      expect(result.error, isNull);
      expect(result.items.length, 1);
      expect(result.items.first.cardName, '국민카드');
      expect(result.items.first.merchant, '스타벅스 강남점');
      expect(result.items.first.brandTag, '외식');
      expect(result.items.first.amount, 12500);
    });

    test('Handles password-protected OLE2 file error and supports unlimited multi-file uploads', () {
      // OLE2 magic + EncryptedPackage marker
      final encryptedBytes = Uint8List.fromList([
        0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1,
        ...utf8.encode('EncryptedPackage'),
      ]);
      final encRes = ExcelParserService.parseSingleCardFile(
        RawUploadFile(name: 'locked.xlsx', bytes: encryptedBytes),
      );
      expect(encRes.items, isEmpty);
      expect(encRes.error, contains('비밀번호'));

      final csvBytes = Uint8List.fromList(
        utf8.encode('이용일,가맹점,금액\n2026-12-01,이마트,10000\n'),
      );
      final files = List.generate(
        25,
        (i) => RawUploadFile(name: 'card_$i.csv', bytes: csvBytes),
      );
      final batch = ExcelParserService.parseCardFiles(files);
      expect(batch.isTruncated, isFalse);
      expect(batch.succeeded.length, 25);
      expect(batch.combined.length, 25);
    });

    test('Parses bank deposits ignoring 출금/잔액 columns and keeping only 입금액', () {
      const bankCsv = '거래일자,입금자명,출금액,입금액,잔액,메모\n'
          '2026-12-01,(주)알파,0,1500000,3200000,12월 정산\n'
          '2026-12-02,카드대금출금,450000,0,2750000,자동이체\n'
          '2026-12-05,홍길동,0,250000,3000000,자재비\n'
          '합계,,450000,1750000,,\n';
      final bytes = Uint8List.fromList(utf8.encode(bankCsv));
      final depRes = ExcelParserService.parseDepositFiles([
        RawUploadFile(name: 'bank_dec.csv', bytes: bytes),
      ]);

      expect(depRes.succeededCount, 1);
      expect(depRes.records.length, 2);
      expect(depRes.records[0].payerName, '(주)알파');
      expect(depRes.records[0].amount, 1500000);
      expect(depRes.records[0].memo, '12월 정산');
      expect(depRes.records[1].payerName, '홍길동');
      expect(depRes.records[1].amount, 250000);
    });

    test('Exports sample XLSX and 3-sheet analysis report XLSX cleanly', () {
      final sampleXlsx = ExcelExportService.buildSampleStatementXlsx();
      final reparsed = ExcelParserService.parseSingleCardFile(
        RawUploadFile(name: 'sample.xlsx', bytes: sampleXlsx),
      );
      expect(reparsed.error, isNull);
      expect(reparsed.items.length, 24);

      final sample = defaultSampleTransactions();
      final summary = AnalyticsService.computeAnalytics(sample, PlannerConfig.initial());
      final reportBytes = ExcelExportService.buildAnalysisReportXlsx(
        transactions: sample,
        analytics: summary,
      );
      final reportWorkbook = Excel.decodeBytes(reportBytes);
      expect(reportWorkbook.tables.keys, containsAll(['이용내역', '2027_할부예측', '카테고리통계']));
    });

    test('Preserves 국민/삼성/현대/롯데 issuer from filename even when card column says 본인 or card number', () {
      final kb = RawUploadFile(
        name: '1월 국민카드.csv',
        bytes: Uint8List.fromList(utf8.encode(
          '이용일,카드구분,카드번호,가맹점명,결제방법,이용금액\n'
          '2026-12-10,본인,4579-****-****-1234,애플스토어,할부 2/6,150000\n',
        )),
      );
      final samsung = RawUploadFile(
        name: '1월 삼성카드.csv',
        bytes: Uint8List.fromList(utf8.encode(
          '이용일,이용카드,가맹점명,결제방법,이용금액\n'
          '2026-12-11,taptap O,SKT 이동통신요금,일시불,85000\n',
        )),
      );
      final hyundai = RawUploadFile(
        name: '1월 현대카드.csv',
        bytes: Uint8List.fromList(utf8.encode(
          '이용일,카드구분,이용카드,가맹점명,결제방법,이용금액\n'
          '2026-12-12,신용,M BOOST,리볼빙 이월잔액,리볼빙,1200000\n',
        )),
      );
      final lotte = RawUploadFile(
        name: '1월 롯데카드.csv',
        bytes: Uint8List.fromList(utf8.encode(
          '이용일,카드구분,가맹점명,결제방법,이용금액\n'
          '2026-12-13,본인 5234,이마트,일시불,210000\n',
        )),
      );

      final batch = ExcelParserService.parseCardFiles([kb, samsung, hyundai, lotte]);
      expect(batch.succeeded.length, 4);
      expect(batch.combined.map((t) => t.cardName).toSet(), {
        '국민카드',
        '삼성카드',
        '현대카드',
        '롯데카드',
      });

      final cfg = PlannerConfig.initial().copyWith(expectedGroceryMonthly: 300000);
      final summary = AnalyticsService.computeAnalytics(batch.combined, cfg);
      final plan = AnalyticsService.computeSavingsPlan(summary, cfg);
      final stmt = AnalyticsService.computeExpectedStatement(
        summary: summary,
        plan: plan,
        fixedItems: const [],
        config: cfg,
        transactions: batch.combined,
      );
      final febCards = {for (final c in stmt.rows[1].cardBreakdowns) c.issuer: c};
      expect(febCards['국민카드']?.total, 150000);
      expect(febCards['삼성카드']?.total, 85000);
      expect(febCards['현대카드']?.total, greaterThan(0));
      expect(febCards['롯데카드']?.total, 300000);
    });

    test('Handles 1/1 lumpsum vs 2/6 installment, monthly billing column priority, cancellations, and subtotals', () {
      // Simulates real KB/Hyundai statement with 이용금액 (full price) + 결제예정금액 (monthly bill),
      // 1/1 lumpsum, 2/6 installment, negative cancellation, 취소 status, and 일시불 소계.
      final statement = RawUploadFile(
        name: '1월 국민카드.csv',
        bytes: Uint8List.fromList(utf8.encode(
          '이용일,가맹점명,할부회차,상태,이용금액,결제예정금액\n'
          '2026-12-01,스타벅스,1/1,정상,12000,12000\n'
          '2026-12-02,애플스토어,2/6,정상,1200000,200000\n'
          '2026-12-03,취소가맹점,1/1,정상,50000,50000\n'
          '2026-12-04,취소가맹점,1/1,정상,-50000,-50000\n'
          '2026-12-05,승인취소건,1/1,취소,80000,80000\n'
          ',일시불 소계,,,12000,12000\n'
          ',할부 소계,,,1200000,200000\n'
          '합계,,,,,212000\n',
        )),
      );
      final res = ExcelParserService.parseSingleCardFile(statement);
      expect(res.error, isNull);
      expect(res.items.length, 2);

      final starbucks = res.items.firstWhere((t) => t.merchant == '스타벅스');
      expect(starbucks.payType, '일시불');
      expect(starbucks.amount, 12000);

      final apple = res.items.firstWhere((t) => t.merchant == '애플스토어');
      expect(apple.payType, '할부');
      expect(apple.instCurrent, 2);
      expect(apple.instTotal, 6);
      expect(apple.amount, 200000); // Picked 결제예정금액, NOT 1,200,000 이용금액!
    });
  });
}

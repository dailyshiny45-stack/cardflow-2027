import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cp949_codec/cp949_codec.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xl;
import 'package:spreadsheet_decoder/spreadsheet_decoder.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/categories.dart';
import '../core/utils/formatters.dart';
import '../models/card_transaction.dart';
import '../models/deposit_record.dart';

class RawUploadFile {
  const RawUploadFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

class SingleCardParseResult {
  const SingleCardParseResult({
    required this.name,
    required this.items,
    this.error,
  });

  final String name;
  final List<CardTransaction> items;
  final String? error;
}

class BatchCardParseResult {
  const BatchCardParseResult({
    required this.succeeded,
    required this.failed,
    required this.combined,
    required this.isTruncated,
  });

  final List<SingleCardParseResult> succeeded;
  final List<SingleCardParseResult> failed;
  final List<CardTransaction> combined;
  final bool isTruncated;
}

class BatchDepositParseResult {
  const BatchDepositParseResult({
    required this.records,
    required this.succeededCount,
    required this.failedFiles,
    required this.isTruncated,
  });

  final List<DepositRecord> records;
  final int succeededCount;
  final List<String> failedFiles;
  final bool isTruncated;
}

class ExcelParserService {
  static const _uuid = Uuid();

  /// Decodes raw bytes using UTF-8 first, falling back to EUC-KR/CP949 on replacement char or error.
  static String decodeKoreanText(Uint8List bytes) {
    // Strip UTF-8 BOM if present
    var data = bytes;
    if (data.length >= 3 && data[0] == 0xEF && data[1] == 0xBB && data[2] == 0xBF) {
      data = data.sublist(3);
    }

    String utf8Text = '';
    var utf8Failed = false;
    try {
      utf8Text = utf8.decode(data, allowMalformed: false);
    } catch (_) {
      utf8Failed = true;
      utf8Text = utf8.decode(data, allowMalformed: true);
    }

    if (utf8Failed || utf8Text.contains('\uFFFD')) {
      try {
        return cp949.decode(data);
      } catch (_) {
        return utf8Text;
      }
    }
    return utf8Text;
  }

  /// Detects encrypted OLE2/OOXML containers (common when Korean card statements have a password).
  static bool _looksPasswordProtected(Uint8List bytes) {
    if (bytes.length < 8) return false;
    // OLE2 compound document magic: D0 CF 11 E0 A1 B1 1A E1
    final isOle2 = bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0 &&
        bytes[4] == 0xA1 &&
        bytes[5] == 0xB1 &&
        bytes[6] == 0x1A &&
        bytes[7] == 0xE1;
    if (!isOle2) return false;
    // Check UTF-16LE / ASCII markers for EncryptedPackage or EncryptionInfo
    final latin = String.fromCharCodes(bytes.take(math.min(bytes.length, 4096)));
    return latin.contains('E\x00n\x00c\x00r\x00y\x00p\x00t\x00e\x00d') ||
        latin.contains('EncryptedPackage');
  }

  /// Extracts all sheets as 2D string/value matrices from .xlsx, .xls, HTML-.xls, or .csv.
  static List<List<List<dynamic>>> extractMatrices(Uint8List bytes, String fileName) {
    if (bytes.isEmpty) {
      throw const FormatException('빈 파일입니다.');
    }
    if (_looksPasswordProtected(bytes)) {
      throw const FormatException('password_protected');
    }

    final lower = fileName.toLowerCase();
    if (lower.endsWith('.csv')) {
      final text = decodeKoreanText(bytes);
      final rows = const CsvToListConverter(
        shouldParseNumbers: false,
        eol: '\n',
      ).convert(text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
      return [rows];
    }

    // Try binary XLSX via spreadsheet_decoder first (fast & tolerant)
    final isZipMagic = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
    if (isZipMagic) {
      try {
        final decoder = SpreadsheetDecoder.decodeBytes(bytes, update: false);
        final sheets = <List<List<dynamic>>>[];
        for (final table in decoder.tables.values) {
          sheets.add(table.rows);
        }
        if (sheets.isNotEmpty) return sheets;
      } catch (_) {
        // Fallback to excel package
      }

      try {
        final workbook = xl.Excel.decodeBytes(bytes);
        final sheets = <List<List<dynamic>>>[];
        for (final sheet in workbook.tables.values) {
          final matrix = sheet.rows
              .map((r) => r.map((cell) => _unwrapExcelCell(cell?.value)).toList())
              .toList();
          sheets.add(matrix);
        }
        if (sheets.isNotEmpty) return sheets;
      } catch (e) {
        if (e.toString().toLowerCase().contains('password') ||
            e.toString().toLowerCase().contains('encrypt')) {
          throw const FormatException('password_protected');
        }
      }
    }

    // Korean card issuers frequently export HTML <table> or tab-separated text with .xls extension
    final text = decodeKoreanText(bytes);
    if (RegExp(r'<table|<tr|<td', caseSensitive: false).hasMatch(text)) {
      final htmlMatrices = _parseHtmlTables(text);
      if (htmlMatrices.isNotEmpty) return htmlMatrices;
    }

    // Fallback: tab-separated or comma-separated text disguised as .xls
    if (text.contains('\t') || text.contains(',')) {
      final delimiter = text.contains('\t') ? '\t' : ',';
      final rows = CsvToListConverter(
        fieldDelimiter: delimiter,
        shouldParseNumbers: false,
        eol: '\n',
      ).convert(text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
      if (rows.length >= 2) return [rows];
    }

    throw const FormatException('unsupported_binary_xls');
  }

  static dynamic _unwrapExcelCell(xl.CellValue? val) {
    if (val == null) return '';
    return switch (val) {
      xl.TextCellValue(:final value) => value.text ?? value.toString(),
      xl.IntCellValue(:final value) => value,
      xl.DoubleCellValue(:final value) => value,
      xl.DateCellValue(:final year, :final month, :final day) =>
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
      xl.DateTimeCellValue(:final year, :final month, :final day) =>
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
      xl.BoolCellValue(:final value) => value.toString(),
      xl.FormulaCellValue(:final formula) => formula,
      xl.TimeCellValue() => val.toString(),
    };
  }

  static List<List<List<dynamic>>> _parseHtmlTables(String html) {
    final tables = <List<List<dynamic>>>[];
    final tableRegex = RegExp(r'<table[^>]*>([\s\S]*?)</table>', caseSensitive: false);
    final rowRegex = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final cellRegex = RegExp(r'<t[hd][^>]*>([\s\S]*?)</t[hd]>', caseSensitive: false);

    final matches = tableRegex.allMatches(html).toList();
    final fragments = matches.isNotEmpty ? matches.map((m) => m.group(1) ?? '').toList() : [html];

    for (final frag in fragments) {
      final matrix = <List<dynamic>>[];
      for (final rowMatch in rowRegex.allMatches(frag)) {
        final rowHtml = rowMatch.group(1) ?? '';
        final row = <dynamic>[];
        for (final cellMatch in cellRegex.allMatches(rowHtml)) {
          final raw = cellMatch.group(1) ?? '';
          final cleaned = raw
              .replaceAll(RegExp(r'<[^>]+>'), ' ')
              .replaceAll('&nbsp;', ' ')
              .replaceAll('&amp;', '&')
              .replaceAll('&lt;', '<')
              .replaceAll('&gt;', '>')
              .replaceAll('&quot;', '"')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          row.add(cleaned);
        }
        if (row.isNotEmpty) matrix.add(row);
      }
      if (matrix.length >= 2) tables.add(matrix);
    }
    return tables;
  }

  static int _findColumnIndex(
    List<String> headers,
    RegExp primary, [
    RegExp? exclude,
  ]) {
    for (var i = 0; i < headers.length; i++) {
      final h = headers[i];
      if (h.isEmpty) continue;
      if (exclude != null && exclude.hasMatch(h)) continue;
      if (primary.hasMatch(h)) return i;
    }
    return -1;
  }

  static List<CardTransaction> parseCardSheetRows(
    List<List<dynamic>> matrix,
    String fallbackCardName,
  ) {
    if (matrix.length < 2) return const [];

    int headerScore(List<dynamic> row) {
      final text = row.map((c) => (c ?? '').toString().replaceAll(RegExp(r'\s+'), '')).join('|');
      var score = 0;
      if (RegExp(r'금액|원금|매출액|청구액|승인액|결제액|amount|price', caseSensitive: false).hasMatch(text)) {
        score += 3;
      }
      if (RegExp(r'가맹점|이용처|사용처|거래처|적요|내용|상호|merchant', caseSensitive: false).hasMatch(text)) {
        score += 3;
      }
      if (RegExp(r'이용일|승인일|거래일|결제일|매출일|일자|날짜|date', caseSensitive: false).hasMatch(text)) {
        score += 2;
      }
      if (RegExp(r'결제구분|결제방법|거래구분|할부|일시불|type', caseSensitive: false).hasMatch(text)) {
        score += 2;
      }
      if (RegExp(r'카드명|이용카드|카드구분|카드번호|card', caseSensitive: false).hasMatch(text)) {
        score += 1;
      }
      return score;
    }

    var headerIdx = -1;
    var bestScore = 0;
    final scanLimit = math.min(30, matrix.length);
    for (var r = 0; r < scanLimit; r++) {
      final sc = headerScore(matrix[r]);
      if (sc > bestScore) {
        bestScore = sc;
        headerIdx = r;
      }
    }

    if (headerIdx == -1 || bestScore < 3) return const [];

    final headers = matrix[headerIdx]
        .map((c) => (c ?? '').toString().replaceAll(RegExp(r'\s+'), '').trim())
        .toList();

    // 3-tier amount column priority:
    // Tier 1: Monthly billed/scheduled payment amount (e.g. 결제예정금액, 당월청구금액, 결제금액)
    // Tier 2: Monthly billed principal (e.g. 결제원금, 청구원금, 원금)
    // Tier 3: General transaction/approval amount (e.g. 이용금액, 승인금액, 금액)
    final colAmtTier1 = _findColumnIndex(
      headers,
      RegExp(
        r'결제예정금액|결제예정액|이번달결제|당월결제|당월청구|이번달청구|청구금액|청구액|결제할금액|실결제금액|결제금액',
        caseSensitive: false,
      ),
      RegExp(r'할인|취소|잔액|수수료|이자|포인트|혜택|적립|합계|누계|총'),
    );
    final colAmtTier2 = colAmtTier1 >= 0
        ? colAmtTier1
        : _findColumnIndex(
            headers,
            RegExp(r'청구원금|결제원금|원금', caseSensitive: false),
            RegExp(r'잔여|남은|잔액|총|합계|누계|할인|취소|수수료|이자'),
          );
    final colAmt = colAmtTier2 >= 0
        ? colAmtTier2
        : _findColumnIndex(
            headers,
            RegExp(
              r'이용금액|승인금액|매출금액|원화금액|사용금액|금액|amount|price',
              caseSensitive: false,
            ),
            RegExp(r'할인|취소|잔액|수수료|이자|포인트|혜택|적립|합계|누계'),
          );
    final colAmtFallback = colAmt >= 0
        ? colAmt
        : _findColumnIndex(
            headers,
            RegExp(r'금액|원금|amount|price', caseSensitive: false),
            RegExp(r'할인|취소|잔액|수수료|이자|포인트|혜택|적립'),
          );
    if (colAmtFallback < 0) return const [];

    final colMerchant = _findColumnIndex(
      headers,
      RegExp(r'이용가맹점|가맹점명|가맹점|이용처|사용처|거래처|적요|내용|상호|merchant|desc', caseSensitive: false),
    );
    final colStatus = _findColumnIndex(
      headers,
      RegExp(r'취소여부|승인상태|매출상태|결제상태|거래상태|상태|status', caseSensitive: false),
    );
    final colCardPrimary = _findColumnIndex(
      headers,
      RegExp(r'이용카드|카드명|카드종류|card\s*name', caseSensitive: false),
      RegExp(r'구분|번호'),
    );
    final colCard = colCardPrimary >= 0
        ? colCardPrimary
        : _findColumnIndex(
            headers,
            RegExp(r'카드구분|카드번호|카드|card', caseSensitive: false),
          );
    final fileIssuer = detectKnownCardIssuer(fallbackCardName);
    String? sheetHeaderIssuer;
    if (fileIssuer == null) {
      for (var r = 0; r <= headerIdx && sheetHeaderIssuer == null; r++) {
        for (final cell in matrix[r]) {
          final detected = detectKnownCardIssuer((cell ?? '').toString());
          if (detected != null) {
            sheetHeaderIssuer = detected;
            break;
          }
        }
      }
    }
    final colDate = _findColumnIndex(
      headers,
      RegExp(r'이용일자|이용일|승인일자|승인일|거래일자|거래일|결제일자|결제일|매출일|일자|날짜|date', caseSensitive: false),
    );
    final colPayTypePrimary = _findColumnIndex(
      headers,
      RegExp(r'결제구분|결제방법|결제유형|거래구분|이용구분|할부구분|할부여부|매출종류|상품구분', caseSensitive: false),
      RegExp(r'카드구분|회원구분|본인|가족|국내|해외|승인구분'),
    );
    final colPayType = colPayTypePrimary >= 0
        ? colPayTypePrimary
        : _findColumnIndex(
            headers,
            RegExp(r'구분|유형|type', caseSensitive: false),
            RegExp(r'카드구분|회원구분|본인|가족|국내|해외|승인구분'),
          );
    final colInstTotal = _findColumnIndex(
      headers,
      RegExp(r'총할부|할부개월|할부기간|할부|insttotal', caseSensitive: false),
      RegExp(r'회차|여부|구분|수수료|이자|잔액|원금'),
    );
    final colInstCurr = _findColumnIndex(
      headers,
      RegExp(r'현재회차|결제회차|할부회차|회차|instcurrent', caseSensitive: false),
    );
    final colCat = _findColumnIndex(
      headers,
      RegExp(r'카테고리|분류|업종|category', caseSensitive: false),
    );
    final colRec = _findColumnIndex(
      headers,
      RegExp(r'정기|고정|recurring', caseSensitive: false),
    );

    final parsed = <CardTransaction>[];
    final now = DateTime.now().toUtc();

    dynamic cellAt(List<dynamic> row, int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';
    final summaryLabelRegex = RegExp(
      r'(^|\s)(합계|소계|총계|총\s*합계|이용합계|청구합계|결제합계|총\s*이용금액|결제예정금액|누계)$|^(합계|소계|총계|일시불\s*소계|할부\s*소계|국내\s*소계|해외\s*소계|본인\s*합계|카드\s*합계)',
    );

    for (var r = headerIdx + 1; r < matrix.length; r++) {
      final row = matrix[r];
      if (row.isEmpty) continue;

      final firstCell = cellAt(row, 0).toString().trim();
      final merchantRaw = cellAt(row, colMerchant).toString().trim();
      final dateRaw = colDate >= 0 ? cellAt(row, colDate).toString().trim() : '';
      final rawType = cellAt(row, colPayType).toString().trim();
      final statusRaw = colStatus >= 0 ? cellAt(row, colStatus).toString().trim() : '';
      final rowText = row.map((c) => (c ?? '').toString()).join(' ');

      // Skip repeated header rows inside multi-section statements
      if (merchantRaw == '가맹점명' || merchantRaw == '가맹점' || dateRaw == '이용일' || dateRaw == '이용일자') {
        continue;
      }

      // Skip subtotal / grand-total summary rows
      if (summaryLabelRegex.hasMatch(firstCell) ||
          summaryLabelRegex.hasMatch(merchantRaw) ||
          summaryLabelRegex.hasMatch(dateRaw) ||
          summaryLabelRegex.hasMatch(rawType)) {
        continue;
      }
      if (RegExp(r'합계|소계|총계|누계').hasMatch(rowText) &&
          colDate >= 0 &&
          dateRaw.isEmpty &&
          !RegExp(r'리볼빙|이월').hasMatch(rowText)) {
        continue;
      }

      // Skip explicitly cancelled transactions in approval statements
      if (statusRaw.isNotEmpty && RegExp(r'취소|환불|거절|실패').hasMatch(statusRaw)) {
        continue;
      }
      if (RegExp(r'승인취소|매출취소|전체취소|결제취소').hasMatch(rawType)) {
        continue;
      }

      final signedAmount = parseSignedAmountCell(cellAt(row, colAmtFallback));
      if (signedAmount == 0) continue;

      final cardRaw = cellAt(row, colCard).toString().trim();
      final rowIssuer = detectKnownCardIssuer(cardRaw);
      final String card;
      if (fileIssuer != null) {
        card = fileIssuer;
      } else if (rowIssuer != null) {
        card = rowIssuer;
      } else if (sheetHeaderIssuer != null) {
        card = sheetHeaderIssuer;
      } else if (cardRaw.isNotEmpty) {
        card = cardRaw;
      } else {
        card = fallbackCardName;
      }

      // Negative amount = cancellation / refund / billing discount:
      // Never convert to positive; net against matching earlier charge if present.
      if (signedAmount < 0) {
        final cancelAmt = -signedAmount;
        final matchIdx = parsed.lastIndexWhere(
          (t) =>
              t.cardName == card &&
              t.amount == cancelAmt &&
              (merchantRaw.isEmpty || t.merchant == merchantRaw),
        );
        if (matchIdx >= 0) {
          parsed.removeAt(matchIdx);
        }
        continue;
      }

      final amount = signedAmount;
      final merchant = merchantRaw.isNotEmpty ? merchantRaw : '결제건 ${parsed.length + 1}';
      final date = colDate >= 0 ? normalizeDateCell(cellAt(row, colDate)) : '2026-12-22';

      final rawInstTotal = cellAt(row, colInstTotal).toString().trim();
      final rawInstCurr = cellAt(row, colInstCurr).toString().trim();

      var payType = '일시불';
      var instTotal = 1;
      var instCurrent = 1;

      if (RegExp(r'리볼빙|이월').hasMatch(rawType) || RegExp(r'리볼빙|이월').hasMatch(merchant)) {
        payType = '리볼빙';
      } else {
        // Check explicit "current/total" slash format first (e.g. "2/6", "03/12", "1/1")
        // Note: "1/1" or "01/01" means 일시불, NOT an installment!
        final slashMatch = RegExp(r'(\d{1,2})\s*/\s*(\d{1,2})').firstMatch(
          '$rawType $rawInstTotal $rawInstCurr',
        );
        if (slashMatch != null) {
          final parsedCurr = int.tryParse(slashMatch.group(1)!) ?? 1;
          final parsedTot = int.tryParse(slashMatch.group(2)!) ?? 1;
          if (parsedTot >= 2) {
            payType = '할부';
            instTotal = parsedTot.clamp(2, 60);
            instCurrent = parsedCurr.clamp(1, instTotal);
          }
        } else {
          final monthsMatch = RegExp(r'(\d{1,2})\s*개월').firstMatch('$rawType $rawInstTotal');
          final plainTotalDigits =
              int.tryParse(rawInstTotal.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          final isExplicitInstType =
              RegExp(r'할부').hasMatch(rawType) && !RegExp(r'일시불|무할부|할부없음').hasMatch(rawType);

          if (monthsMatch != null) {
            final mVal = int.tryParse(monthsMatch.group(1)!) ?? 1;
            if (mVal >= 2) {
              payType = '할부';
              instTotal = mVal.clamp(2, 60);
              instCurrent = (int.tryParse(rawInstCurr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1)
                  .clamp(1, instTotal);
            }
          } else if (plainTotalDigits >= 2 && plainTotalDigits <= 60) {
            payType = '할부';
            instTotal = plainTotalDigits;
            instCurrent = (int.tryParse(rawInstCurr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1)
                .clamp(1, instTotal);
          } else if (isExplicitInstType) {
            payType = '할부';
            final typeDigits = int.tryParse(rawType.replaceAll(RegExp(r'[^0-9]'), '')) ?? 3;
            instTotal = (typeDigits >= 2 && typeDigits <= 60) ? typeDigits : 3;
            instCurrent = (int.tryParse(rawInstCurr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1)
                .clamp(1, instTotal);
          }
        }
      }

      final rawCat = cellAt(row, colCat).toString().trim();
      final category = rawCat.isNotEmpty ? rawCat : autoClassifyCategory(merchant, payType);
      final recRaw = cellAt(row, colRec).toString().trim();
      final recurring = recRaw.isNotEmpty
          ? RegExp(r'y|true|1|정기|예', caseSensitive: false).hasMatch(recRaw)
          : isLikelyRecurring(merchant, category);

      parsed.add(
        CardTransaction(
          id: _uuid.v4(),
          date: date,
          cardName: card,
          merchant: merchant,
          category: category,
          brandTag: classifyBrandType(merchant, category),
          payType: payType,
          amount: amount,
          instTotal: instTotal,
          instCurrent: instCurrent,
          isRecurring: recurring,
          updatedAt: now,
        ),
      );
    }

    return parsed;
  }

  static SingleCardParseResult parseSingleCardFile(RawUploadFile file) {
    try {
      final fallbackCardName =
          file.name.replaceAll(RegExp(r'\.(xlsx|xls|csv)$', caseSensitive: false), '');
      final matrices = extractMatrices(file.bytes, file.name);

      var bestItems = <CardTransaction>[];
      for (final matrix in matrices) {
        final items = parseCardSheetRows(
          matrix,
          fallbackCardName.isEmpty ? '내 카드' : fallbackCardName,
        );
        if (items.length > bestItems.length) {
          bestItems = items;
        }
      }

      if (bestItems.isEmpty) {
        return SingleCardParseResult(
          name: file.name,
          items: const [],
          error:
              '인식 가능한 이용내역 표(날짜·가맹점·금액)를 찾지 못했습니다. 비밀번호가 걸려있거나 양식이 다른 경우 샘플 엑셀 형식으로 저장해 주세요.',
        );
      }
      return SingleCardParseResult(name: file.name, items: bestItems);
    } on FormatException catch (e) {
      if (e.message == 'password_protected') {
        return SingleCardParseResult(
          name: file.name,
          items: const [],
          error: '비밀번호가 설정된 엑셀 파일입니다. 엑셀에서 암호를 해제한 뒤 다시 올려주세요.',
        );
      }
      if (e.message == 'unsupported_binary_xls') {
        return SingleCardParseResult(
          name: file.name,
          items: const [],
          error: '구형 바이너리 .xls 파일은 암호화되었거나 미지원 포맷입니다. 엑셀에서 .xlsx 또는 .csv로 저장해 주세요.',
        );
      }
      return SingleCardParseResult(
        name: file.name,
        items: const [],
        error: '파일을 읽을 수 없습니다 (${e.message}). 손상되지 않은 .xlsx/.xls/.csv 파일인지 확인해 주세요.',
      );
    } catch (_) {
      return SingleCardParseResult(
        name: file.name,
        items: const [],
        error: '파일을 읽을 수 없습니다. 손상되지 않은 .xlsx/.xls/.csv 파일인지 확인해 주세요.',
      );
    }
  }

  static BatchCardParseResult parseCardFiles(List<RawUploadFile> files) {
    final validFiles = files
        .where((f) => RegExp(r'\.(xlsx|xls|csv)$', caseSensitive: false).hasMatch(f.name))
        .toList();

    final succeeded = <SingleCardParseResult>[];
    final failed = <SingleCardParseResult>[];
    final combined = <CardTransaction>[];

    for (final file in validFiles) {
      final result = parseSingleCardFile(file);
      if (result.items.isNotEmpty) {
        succeeded.add(result);
        combined.addAll(result.items);
      } else {
        failed.add(result);
      }
    }

    return BatchCardParseResult(
      succeeded: succeeded,
      failed: failed,
      combined: combined,
      isTruncated: false,
    );
  }

  // ===== 통장 입금 내역 파서 =====

  static List<DepositRecord> parseDepositSheetRows(List<List<dynamic>> matrix) {
    if (matrix.length < 2) return const [];

    int scoreRow(List<dynamic> row) {
      final text = row.map((c) => (c ?? '').toString().replaceAll(RegExp(r'\s+'), '')).join('|');
      var sc = 0;
      if (RegExp(r'입금|맡기신금액|입금액|금액|amount', caseSensitive: false).hasMatch(text)) sc += 3;
      if (RegExp(r'입금자|보낸분|거래처|적요|내용|받는분|이름|name', caseSensitive: false).hasMatch(text)) sc += 3;
      if (RegExp(r'날짜|일자|거래일|입금일|date', caseSensitive: false).hasMatch(text)) sc += 2;
      return sc;
    }

    var headerIdx = -1;
    var bestScore = 0;
    for (var r = 0; r < math.min(30, matrix.length); r++) {
      final sc = scoreRow(matrix[r]);
      if (sc > bestScore) {
        bestScore = sc;
        headerIdx = r;
      }
    }
    if (headerIdx == -1 || bestScore < 3) return const [];

    final headers = matrix[headerIdx]
        .map((c) => (c ?? '').toString().replaceAll(RegExp(r'\s+'), '').trim())
        .toList();

    final colAmt = _findColumnIndex(
      headers,
      RegExp(r'입금액|입금금액|맡기신금액|입금|거래금액|금액|amount', caseSensitive: false),
      RegExp(r'입금자|입금일|출금|찾으신|잔액|수수료'),
    );
    final colAmtFallback = colAmt >= 0
        ? colAmt
        : _findColumnIndex(
            headers,
            RegExp(r'금액|입금|amount', caseSensitive: false),
            RegExp(r'입금자|입금일|잔액|출금|찾으신'),
          );
    if (colAmtFallback < 0) return const [];

    final colName = _findColumnIndex(
      headers,
      RegExp(r'입금자|보낸분|거래처|이름|성명|적요|내용|기재내용|name', caseSensitive: false),
    );
    final colDate = _findColumnIndex(
      headers,
      RegExp(r'거래일자|거래일|입금일자|입금일|일자|날짜|date', caseSensitive: false),
    );
    final colMemo = _findColumnIndex(
      headers,
      RegExp(r'메모|비고|내역|적요|memo', caseSensitive: false),
    );

    dynamic cellAt(List<dynamic> row, int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';

    final out = <DepositRecord>[];
    final now = DateTime.now().toUtc();

    for (var r = headerIdx + 1; r < matrix.length; r++) {
      final row = matrix[r];
      if (row.isEmpty) continue;
      final firstCell = cellAt(row, 0).toString().trim();
      if (RegExp(r'^(합계|소계|총계|총\s*합계|입금합계)').hasMatch(firstCell)) continue;
      final amount = parseAmountCell(cellAt(row, colAmtFallback));
      if (amount <= 0) continue;

      final rawName = cellAt(row, colName).toString().trim();
      final name = rawName.isNotEmpty ? rawName : '입금건 ${out.length + 1}';
      if (RegExp(r'^(합계|소계|총계)').hasMatch(name)) continue;

      final date = colDate >= 0
          ? normalizeDateCell(cellAt(row, colDate), fallback: '2026-12-29')
          : '2026-12-29';
      final memo = (colMemo >= 0 && colMemo != colName)
          ? cellAt(row, colMemo).toString().trim()
          : '';

      out.add(
        DepositRecord(
          id: _uuid.v4(),
          date: date,
          payerName: name,
          amount: amount,
          status: 'paid',
          memo: memo,
          updatedAt: now,
        ),
      );
    }

    return out;
  }

  static BatchDepositParseResult parseDepositFiles(List<RawUploadFile> files) {
    final validFiles = files
        .where((f) => RegExp(r'\.(xlsx|xls|csv)$', caseSensitive: false).hasMatch(f.name))
        .toList();

    final records = <DepositRecord>[];
    var succeededCount = 0;
    final failedFiles = <String>[];

    for (final file in validFiles) {
      try {
        final matrices = extractMatrices(file.bytes, file.name);
        var best = <DepositRecord>[];
        for (final mx in matrices) {
          final rows = parseDepositSheetRows(mx);
          if (rows.length > best.length) best = rows;
        }
        if (best.isNotEmpty) {
          succeededCount++;
          records.addAll(best);
        } else {
          failedFiles.add(file.name);
        }
      } catch (_) {
        failedFiles.add(file.name);
      }
    }

    return BatchDepositParseResult(
      records: records,
      succeededCount: succeededCount,
      failedFiles: failedFiles,
      isTruncated: false,
    );
  }
}

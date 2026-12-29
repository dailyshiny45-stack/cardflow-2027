import 'package:intl/intl.dart';

final NumberFormat _krwFormat = NumberFormat('#,###', 'ko_KR');

String fmtKRW(num? n) {
  final value = (n ?? 0).round();
  return '${_krwFormat.format(value)}원';
}

String fmtSignedKRW(num? n) {
  final value = (n ?? 0).round();
  if (value >= 0) {
    return '+${_krwFormat.format(value)}원';
  }
  return '-${_krwFormat.format(value.abs())}원';
}

String fmtMan(num? n) {
  final man = ((n ?? 0) / 10000).round();
  return '${_krwFormat.format(man)}만원';
}

String fmtShortMan(num? n) {
  final man = ((n ?? 0) / 10000).round();
  return '${_krwFormat.format(man)}만';
}

/// Normalizes Excel serial numbers, Korean date strings, or ISO strings to YYYY-MM-DD.
String normalizeDateCell(dynamic val, {String fallback = '2026-12-22'}) {
  if (val == null) return fallback;
  if (val is DateTime) {
    final y = val.year.toString().padLeft(4, '0');
    final m = val.month.toString().padLeft(2, '0');
    final d = val.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
  if (val is num && val > 20000 && val < 80000) {
    final ms = ((val - 25569) * 86400 * 1000).round();
    final dt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  final str = val.toString().trim();
  if (str.isEmpty) return fallback;

  // Numeric string representing Excel serial date (e.g. "46378")
  final numericSerial = double.tryParse(str);
  if (numericSerial != null && numericSerial > 20000 && numericSerial < 80000) {
    final ms = ((numericSerial - 25569) * 86400 * 1000).round();
    final dt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  final m4 = RegExp(r'(\d{4})[.\-\/년\s]+(\d{1,2})[.\-\/월\s]+(\d{1,2})').firstMatch(str);
  if (m4 != null) {
    return '${m4.group(1)}-${m4.group(2)!.padLeft(2, '0')}-${m4.group(3)!.padLeft(2, '0')}';
  }

  // Compact YYYYMMDD
  final mCompact = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(str);
  if (mCompact != null) {
    return '${mCompact.group(1)}-${mCompact.group(2)}-${mCompact.group(3)}';
  }

  final m2 = RegExp(r'(\d{2})[.\-\/](\d{1,2})[.\-\/](\d{1,2})').firstMatch(str);
  if (m2 != null) {
    return '20${m2.group(1)}-${m2.group(2)!.padLeft(2, '0')}-${m2.group(3)!.padLeft(2, '0')}';
  }

  return str.length >= 10 ? str.substring(0, 10) : fallback;
}

/// Parses an Excel/CSV amount cell to a signed integer in KRW (preserving negatives
/// such as "-50,000" or "(50,000)" for card cancellations/refunds).
int parseSignedAmountCell(dynamic val) {
  if (val == null) return 0;
  if (val is num) return val.isFinite ? val.round() : 0;
  final raw = val.toString().trim();
  if (raw.isEmpty) return 0;
  final isAccountingNegative = raw.startsWith('(') && raw.endsWith(')');
  final cleaned = raw.replaceAll(RegExp(r'[^0-9.\-]'), '');
  if (cleaned.isEmpty || cleaned == '-' || cleaned == '.') return 0;
  final parsed = double.tryParse(cleaned);
  if (parsed == null || !parsed.isFinite) return 0;
  final rounded = parsed.round();
  return isAccountingNegative ? -rounded.abs() : rounded;
}

/// Parses an Excel/CSV amount cell to an absolute integer in KRW.
int parseAmountCell(dynamic val) => parseSignedAmountCell(val).abs();

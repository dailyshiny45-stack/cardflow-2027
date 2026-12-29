import '../../models/card_transaction.dart';

const List<String> kCardCategories = [
  '장보기/마트',
  '외식/배달',
  '카페/간식',
  '공과금/통신',
  '구독/정기결제',
  '쇼핑',
  '교통/주유',
  '의료/생활',
  '리볼빙/금융',
];

const List<String> kPayTypes = ['일시불', '할부', '리볼빙'];

const List<String> kFixedCategories = [
  '통신비',
  '전기비',
  '가스비',
  '수도비',
  '아파트관리비',
  '보험료',
  '구독/OTT',
  '교통비',
  '헬스/학원',
  '기타 고정지출',
];

const List<String> kTrackedBrands = ['쿠팡', '배민', '컬리', '외식', '넥슨'];

String autoClassifyCategory(String merchant, String payType) {
  if (payType == '리볼빙') return '리볼빙/금융';
  final m = merchant.toLowerCase();
  if (RegExp(r'이마트|홈플러스|롯데마트|트레이더스|코스트코|마켓컬리|로켓프레시|하나로마트|슈퍼|식자재|장보기').hasMatch(m)) {
    return '장보기/마트';
  }
  if (RegExp(r'배달|배민|쿠팡이츠|요기요|식당|음식점|치킨|피자|편의점|gs25|cu|세븐일레븐|맥도날드|버거').hasMatch(m)) {
    return '외식/배달';
  }
  if (RegExp(r'스타벅스|커피|카페|투썸|이디야|메가커피|베이커리|파리바게뜨').hasMatch(m)) {
    return '카페/간식';
  }
  if (RegExp(r'skt|kt|lgu|통신|관리비|가스|전기|수도|공과금|보험').hasMatch(m)) {
    return '공과금/통신';
  }
  if (RegExp(r'넷플릭스|유튜브|와우멤버십|네이버플러스|멜론|스포티파이|티빙|디즈니|구독|정기|헬스|필라테스').hasMatch(m)) {
    return '구독/정기결제';
  }
  if (RegExp(r'주유|칼텍스|sk에너지|교통|티머니|택시|카카오t|하이패스|코레일').hasMatch(m)) {
    return '교통/주유';
  }
  if (RegExp(r'병원|치과|약국|의원|올리브영|세탁|미용').hasMatch(m)) {
    return '의료/생활';
  }
  return '쇼핑';
}

bool isLikelyRecurring(String merchant, String category) {
  if (category == '공과금/통신' || category == '구독/정기결제') return true;
  return RegExp(r'정기|자동납부|멤버십|구독|통신|관리비|보험|후불').hasMatch(merchant);
}

String classifyBrandType(String merchant, String category) {
  final m = merchant.toLowerCase();
  if (RegExp(r'넥슨|nexon|게임|스팀|엔씨|넷마블|카카오게임').hasMatch(m)) return '넥슨';
  if (RegExp(r'쿠팡|coupang|로켓프레시|와우').hasMatch(m)) return '쿠팡';
  if (RegExp(r'배달의민족|배민|우아한형제들|요기요|쿠팡이츠|배달').hasMatch(m)) return '배민';
  if (RegExp(r'컬리|kurly|마켓컬리').hasMatch(m)) return '컬리';
  if (category == '외식/배달' ||
      category == '카페/간식' ||
      RegExp(r'식당|음식점|치킨|피자|버거|스타벅스|커피|카페|외식|김밥|국밥').hasMatch(m)) {
    return '외식';
  }
  return '기타';
}

String classifyFixedCategory(String merchant, String rawCategory) {
  final m = merchant.toLowerCase();
  if (RegExp(r'skt|kt|lgu|lg u|알뜰폰|통신|휴대폰|인터넷|유선|모바일').hasMatch(m)) return '통신비';
  if (RegExp(r'한전|전기|전력').hasMatch(m)) return '전기비';
  if (RegExp(r'가스|도시가스').hasMatch(m)) return '가스비';
  if (RegExp(r'수도|상하수도').hasMatch(m)) return '수도비';
  if (RegExp(r'관리비|아파트|하이파킹|주차').hasMatch(m)) return '아파트관리비';
  if (RegExp(r'보험|생명|화재|손해|실비|메리츠|db손해|현대해상').hasMatch(m)) return '보험료';
  if (RegExp(r'넷플릭스|유튜브|티빙|디즈니|왓챠|웨이브|멜론|스포티파이|와우멤버십|네이버플러스|쿠팡와우|구독|정기').hasMatch(m)) {
    return '구독/OTT';
  }
  if (RegExp(r'교통|티머니|민자도로|하이패스|버스|지하철|코레일').hasMatch(m)) return '교통비';
  if (RegExp(r'헬스|피트니스|필라테스|학원|학습지|교육').hasMatch(m)) return '헬스/학원';
  if (rawCategory == '구독/정기결제') return '구독/OTT';
  if (rawCategory == '교통/주유') return '교통비';
  return '기타 고정지출';
}

const List<String> kMajorCardIssuers = [
  '국민카드',
  '삼성카드',
  '현대카드',
  '롯데카드',
];

const List<String> kSelectableCardIssuers = [
  '국민카드',
  '삼성카드',
  '현대카드',
  '롯데카드',
  '신한카드',
  '하나카드',
  '우리카드',
  'NH농협카드',
  '기타 카드',
];

/// Detects a known Korean card issuer from a filename, sheet header, card name,
/// or popular sub-card product name. Returns null when no known issuer matches
/// (e.g. generic column values like "본인", "신용", "1234-****-****-5678").
String? detectKnownCardIssuer(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final lower = s.toLowerCase();
  if (RegExp(r'국민|kb|위시|we:sh|탄탄대로|노리|다담|리브메이트|청춘대로|톡톡').hasMatch(lower)) {
    return '국민카드';
  }
  if (RegExp(r'삼성|samsung|taptap|탭탭|모니모|monimo|숫자카드|\bid\s*(on|simple|select|global|energy|pet|nomad|move|v|all|pocket|달달)').hasMatch(lower)) {
    return '삼성카드';
  }
  if (RegExp(r'현대|hyundai|m\s*boost|m\s*edition|x\s*boost|zero\s*edition|제로\s*에디션|the\s*(red|purple|black|green|pink)|더\s*(레드|퍼플|블랙|그린|핑크)|코스트코\s*리워드').hasMatch(lower)) {
    return '현대카드';
  }
  if (RegExp(r'롯데|lotte|loca|로카|디지로카|digiloca|라이킷|likit').hasMatch(lower)) {
    return '롯데카드';
  }
  if (RegExp(r'신한|shinhan|딥드림|deep\s*dream|미스터라이프|mr\.?\s*life|쏠트래블').hasMatch(lower)) {
    return '신한카드';
  }
  if (RegExp(r'하나|hana|트래블로그|원더카드').hasMatch(lower)) {
    return '하나카드';
  }
  if (RegExp(r'우리|woori|카드의정석').hasMatch(lower)) {
    return '우리카드';
  }
  if (RegExp(r'농협|\bnh\b|올원|zgm').hasMatch(lower)) {
    return 'NH농협카드';
  }
  if (RegExp(r'비씨|\bbc\b|바로카드').hasMatch(lower)) {
    return 'BC카드';
  }
  if (RegExp(r'카카오|kakao').hasMatch(lower)) {
    return '카카오뱅크';
  }
  if (RegExp(r'토스|toss').hasMatch(lower)) {
    return '토스뱅크';
  }
  return null;
}

/// Normalizes raw card names / Excel filenames into a consistent issuer label
/// (e.g., "KB국민 WE:SH" -> "국민카드", "삼성 iD" -> "삼성카드", "LOCA" -> "롯데카드").
String normalizeCardIssuer(String raw) {
  final detected = detectKnownCardIssuer(raw);
  if (detected != null) return detected;
  final s = raw.trim();
  return s.isEmpty ? '기타 카드' : s;
}

List<CardTransaction> defaultSampleTransactions() {
  final now = DateTime.now().toUtc();
  CardTransaction make(
    String id,
    String date,
    String card,
    String merchant,
    String category,
    String payType,
    int amount, {
    int instTotal = 1,
    int instCurrent = 1,
    bool recurring = false,
  }) {
    return CardTransaction(
      id: id,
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
    );
  }

  return [
    make('1', '2026-12-02', '신한카드', '이마트 용산점', '장보기/마트', '일시불', 148000),
    make('2', '2026-12-03', '삼성카드', 'SKT 이동통신요금', '공과금/통신', '일시불', 79000, recurring: true),
    make('3', '2026-12-04', '신한카드', '배달의민족', '외식/배달', '일시불', 42000),
    make('4', '2026-12-05', '삼성카드', 'LG전자 베스트샵 (건조기)', '쇼핑', '할부', 150000, instTotal: 10, instCurrent: 4),
    make('5', '2026-12-06', '신한카드', '쿠팡 로켓프레시', '장보기/마트', '일시불', 68500),
    make('6', '2026-12-07', '현대카드', '넷플릭스 정기결제', '구독/정기결제', '일시불', 17000, recurring: true),
    make('7', '2026-12-08', '현대카드', '유튜브 프리미엄', '구독/정기결제', '일시불', 14900, recurring: true),
    make('8', '2026-12-09', '신한카드', '쿠팡 와우멤버십', '구독/정기결제', '일시불', 7890, recurring: true),
    make('9', '2026-12-10', '삼성카드', '아파트 관리비 자동납부', '공과금/통신', '일시불', 235000, recurring: true),
    make('10', '2026-12-11', '신한카드', '애플스토어 (맥북/아이패드)', '쇼핑', '할부', 210000, instTotal: 12, instCurrent: 5),
    make('11', '2026-12-12', '신한카드', '홈플러스 익스프레스', '장보기/마트', '일시불', 89000),
    make('12', '2026-12-13', '현대카드', '스타벅스 코리아', '카페/간식', '일시불', 24500),
    make('13', '2026-12-14', '삼성카드', 'GS25 편의점', '외식/배달', '일시불', 31200),
    make('14', '2026-12-15', '현대카드', '치과 임플란트 치료비', '의료/생활', '할부', 180000, instTotal: 6, instCurrent: 3),
    make('15', '2026-12-16', '신한카드', '대중교통 (티머니 후불)', '교통/주유', '일시불', 84000, recurring: true),
    make('16', '2026-12-17', '삼성카드', '배달의민족', '외식/배달', '일시불', 53000),
    make('17', '2026-12-18', '신한카드', '이마트 트레이더스', '장보기/마트', '일시불', 162000),
    make('18', '2026-12-19', '현대카드', '겨울 패딩 의류 (백화점)', '쇼핑', '할부', 120000, instTotal: 3, instCurrent: 1),
    make('19', '2026-12-20', '삼성카드', '헬스장 월 정액권', '구독/정기결제', '일시불', 65000, recurring: true),
    make('20', '2026-12-20', '신한카드', '스타벅스 코리아', '카페/간식', '일시불', 19800),
    make('21', '2026-12-21', '현대카드', '리볼빙 이월잔액 (일부결제이월)', '리볼빙/금융', '리볼빙', 1450000),
    make('22', '2026-12-21', '신한카드', 'GS칼텍스 주유소', '교통/주유', '일시불', 75000),
    make('23', '2026-12-22', '삼성카드', '도시가스·전기요금', '공과금/통신', '일시불', 96000, recurring: true),
    make('24', '2026-12-22', '신한카드', '올리브영', '의료/생활', '일시불', 48000),
  ];
}

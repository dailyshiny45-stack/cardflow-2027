import 'dart:math' as math;

class CreditCardOffer {
  const CreditCardOffer({
    required this.id,
    required this.name,
    required this.issuer,
    required this.rankTag,
    required this.annualFee,
    required this.minSpend,
    required this.summary,
    required this.bestFor,
    required this.url,
    required this.calcMonthlyDiscount,
  });

  final String id;
  final String name;
  final String issuer;
  final String rankTag;
  final int annualFee;
  final int minSpend;
  final String summary;
  final String bestFor;
  final String url;
  final int Function(Map<String, int> cats, int total) calcMonthlyDiscount;
}

class ScoredCardOffer {
  const ScoredCardOffer({
    required this.offer,
    required this.monthlyDiscount,
    required this.annualNet,
  });

  final CreditCardOffer offer;
  final int monthlyDiscount;
  final int annualNet;
}

final List<CreditCardOffer> kCardGorillaCatalog = [
  CreditCardOffer(
    id: 'shinhan-mrlife',
    name: '신한카드 Mr.Life',
    issuer: '신한카드',
    rankTag: '2026 카드고릴라 1위',
    annualFee: 15000,
    minSpend: 300000,
    summary: '공과금·통신 10%, 편의점·병원/약국·세탁소 10%, 야간 쇼핑·식음료·택시 10%, 주말 대형마트 10%',
    bestFor: '공과금·장보기·생활비 전반이 고른 직장인 및 1~2인 가구',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      if (total < 300000) return 0;
      final util = math.min((cats['공과금/통신'] ?? 0) * 0.1, 10000.0);
      final mart = math.min((cats['장보기/마트'] ?? 0) * 0.1, 10000.0);
      final life = math.min(
        ((cats['외식/배달'] ?? 0) +
                (cats['카페/간식'] ?? 0) +
                (cats['쇼핑'] ?? 0) +
                (cats['의료/생활'] ?? 0)) *
            0.08,
        20000.0,
      );
      return math.min(util + mart + life, 40000.0).round();
    },
  ),
  CreditCardOffer(
    id: 'samsung-id-select',
    name: '삼성 iD SELECT ALL 카드',
    issuer: '삼성카드',
    rankTag: '2026 카드고릴라 2위',
    annualFee: 20000,
    minSpend: 400000,
    summary: '아파트관리비·통신 10%(선택1), 음식점·편의점·할인점·주유 또는 쇼핑·배달 7%(선택2), OTT·멤버십 50%',
    bestFor: '고정비(통신/관리비) + 구독/멤버십 + 생활 소비 맞춤 조합형',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      if (total < 400000) return 0;
      final fixed = math.min((cats['공과금/통신'] ?? 0) * 0.1, 10000.0);
      final optA = math.min(
        ((cats['외식/배달'] ?? 0) + (cats['장보기/마트'] ?? 0) + (cats['교통/주유'] ?? 0)) * 0.07,
        15000.0,
      );
      final optB = math.min(
        ((cats['쇼핑'] ?? 0) + (cats['의료/생활'] ?? 0) + (cats['외식/배달'] ?? 0)) * 0.07,
        15000.0,
      );
      final sub = math.min((cats['구독/정기결제'] ?? 0) * 0.5, 10000.0);
      return (fixed + math.max(optA, optB) + sub).round();
    },
  ),
  CreditCardOffer(
    id: 'lotte-loca365',
    name: 'LOCA 365 카드',
    issuer: '롯데카드',
    rankTag: '공과금·고정비 특화',
    annualFee: 20000,
    minSpend: 500000,
    summary: '관리비·가스/전기·통신·대중교통·배달앱·보험·학습지 각 10%(월 5천원씩), 디지털 구독 1,500원',
    bestFor: '매달 고정비·공과금·배달·교통 지출이 꾸준한 가구',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      if (total < 500000) return 0;
      final util = math.min((cats['공과금/통신'] ?? 0) * 0.1, 15000.0);
      final transit = math.min((cats['교통/주유'] ?? 0) * 0.1, 5000.0);
      final dining = math.min((cats['외식/배달'] ?? 0) * 0.1, 5000.0);
      final sub = (cats['구독/정기결제'] ?? 0) > 0 ? 1500.0 : 0.0;
      return math.min(util + transit + dining + sub, 36500.0).round();
    },
  ),
  CreditCardOffer(
    id: 'alphabet-s',
    name: '알파벳카드S',
    issuer: '현대/제휴',
    rankTag: '장보기·쇼핑 10% 특화',
    annualFee: 15000,
    minSpend: 300000,
    summary: '온라인몰·대형마트·슈퍼마켓·백화점 10% 청구할인, 커피·편의점·대중교통 5% 청구할인',
    bestFor: '대형마트·슈퍼 장보기와 온라인 쇼핑 비중이 높은 분',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      if (total < 300000) return 0;
      final shopMart = math.min(((cats['장보기/마트'] ?? 0) + (cats['쇼핑'] ?? 0)) * 0.1, 25000.0);
      final daily = math.min(((cats['카페/간식'] ?? 0) + (cats['교통/주유'] ?? 0)) * 0.05, 10000.0);
      return (shopMart + daily).round();
    },
  ),
  CreditCardOffer(
    id: 'kb-mywesh',
    name: 'KB국민 My WE:SH 카드',
    issuer: 'KB국민카드',
    rankTag: '2026 인기 TOP 10',
    annualFee: 15000,
    minSpend: 400000,
    summary: 'KB Pay 10%, 음식점·편의점 10%, 통신·OTT 할인, 배달/커피 등 선택형 5% 할인',
    bestFor: '외식·카페·간편결제·구독 지출이 많은 2030 직장인',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      if (total < 400000) return 0;
      final food = math.min(((cats['외식/배달'] ?? 0) + (cats['카페/간식'] ?? 0)) * 0.1, 15000.0);
      final utilSub = math.min(((cats['공과금/통신'] ?? 0) + (cats['구독/정기결제'] ?? 0)) * 0.1, 10000.0);
      final shop = math.min((cats['쇼핑'] ?? 0) * 0.05, 5000.0);
      return (food + utilSub + shop).round();
    },
  ),
  CreditCardOffer(
    id: 'kb-goodday',
    name: '굿데이카드',
    issuer: 'KB국민카드',
    rankTag: '생활비·주유 스테디셀러',
    annualFee: 10000,
    minSpend: 300000,
    summary: '주유 L당 60원, 통신·교통 10%, 음식점·커피·편의점·약국 10%(실적 60만↑), 학원·피트니스 10%(120만↑)',
    bestFor: '교통·주유·통신·외식 등 일상 지출이 넓은 가구',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      if (total < 300000) return 0;
      final base = math.min(((cats['공과금/통신'] ?? 0) + (cats['교통/주유'] ?? 0)) * 0.1, 15000.0);
      final tier2 = total >= 600000
          ? math.min(
              ((cats['외식/배달'] ?? 0) + (cats['카페/간식'] ?? 0) + (cats['의료/생활'] ?? 0)) * 0.1,
              15000.0,
            )
          : 0.0;
      return (base + tier2).round();
    },
  ),
  CreditCardOffer(
    id: 'woori-super',
    name: '카드의정석2 SUPER',
    issuer: '우리카드',
    rankTag: '무실적 2% 올라운더',
    annualFee: 20000,
    minSpend: 0,
    summary: '전월실적 없이 국내외 가맹점 2% 할인(월 한도 10만원), 5만원 이상 2~3개월 무이자 할부',
    bestFor: '실적 계산이 번거롭거나 월 카드 사용액이 큰 분',
    url: 'https://www.card-gorilla.com/home',
    calcMonthlyDiscount: (cats, total) {
      return math.min(total * 0.02, 100000.0).round();
    },
  ),
];

List<ScoredCardOffer> scoreCardGorillaOffers(Map<String, int> catTotals, int totalMonthlySpend) {
  final list = kCardGorillaCatalog.map((offer) {
    final monthly = offer.calcMonthlyDiscount(catTotals, totalMonthlySpend);
    final annualNet = monthly * 12 - offer.annualFee;
    return ScoredCardOffer(
      offer: offer,
      monthlyDiscount: monthly,
      annualNet: annualNet,
    );
  }).toList();
  list.sort((a, b) => b.annualNet.compareTo(a.annualNet));
  return list;
}

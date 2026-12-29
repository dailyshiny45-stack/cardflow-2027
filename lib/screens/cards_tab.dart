import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/analytics_provider.dart';
import '../widgets/common_cards.dart';

class CardsTab extends ConsumerWidget {
  const CardsTab({super.key});

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scored = ref.watch(cardGorillaRecommendationsProvider);
    final top3 = scored.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PillBadge(text: '카드고릴라 2026 인기 차트 기반', bg: Color(0xFFF3E8FF), fg: Color(0xFF6B21A8)),
                  SizedBox(height: 6),
                  Text('내 소비 패턴 맞춤 신용카드 TOP 3 추천',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text('업로드된 카테고리별 월 지출을 2026 카드고릴라 인기 카드 7종 혜택에 대입해 연 순혜택을 계산했습니다.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                ],
              ),
              FilledButton.icon(
                onPressed: () => _openUrl('https://www.card-gorilla.com/home'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.inkPrimary),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('카드고릴라 바로가기', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // TOP 3 Cards
        ResponsiveGrid(
          mobileCols: 1,
          tabletCols: 3,
          desktopCols: 3,
          children: [
            for (var i = 0; i < top3.length; i++)
              SectionCard(
                borderColor: i == 0 ? AppColors.primary : AppColors.border,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: PillBadge(
                            text: '추천 ${i + 1}위 · ${top3[i].offer.rankTag}',
                            bg: i == 0 ? AppColors.primary : AppColors.surfaceMuted,
                            fg: i == 0 ? Colors.white : AppColors.inkPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(top3[i].offer.issuer,
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(top3[i].offer.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(top3[i].offer.summary,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.inkSecondary, height: 1.4)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          _CardMetricRow('예상 월 할인액', fmtKRW(top3[i].monthlyDiscount), AppColors.primary),
                          const SizedBox(height: 4),
                          _CardMetricRow('연 순혜택 (연회비 차감)', fmtKRW(top3[i].annualNet), AppColors.emeraldDark),
                          const SizedBox(height: 4),
                          _CardMetricRow(
                            '전월실적 / 연회비',
                            '${top3[i].offer.minSpend == 0 ? '무실적' : fmtMan(top3[i].offer.minSpend)} / ${fmtKRW(top3[i].offer.annualFee)}',
                            AppColors.inkPrimary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            top3[i].offer.bestFor,
                            style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton(
                          onPressed: () => _openUrl(top3[i].offer.url),
                          child: const Text('상세 보기 →', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Full 7-Card Comparison Table
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text('카드고릴라 주요 인기 카드 7종 예상 혜택 비교',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  ),
                  TextButton(
                    onPressed: () => _openUrl('https://www.card-gorilla.com/chart'),
                    child: const Text('고릴라차트 전체 보기 →', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 38,
                  dataRowMinHeight: 44,
                  dataRowMaxHeight: 56,
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(label: Text('카드명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    DataColumn(label: Text('전월실적', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    DataColumn(label: Text('연회비', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    DataColumn(label: Text('핵심 혜택', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    DataColumn(numeric: true, label: Text('추정 월 할인', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    DataColumn(numeric: true, label: Text('연 순혜택', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  ],
                  rows: scored.map((c) {
                    return DataRow(cells: [
                      DataCell(Text(c.offer.name,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
                      DataCell(Text(c.offer.minSpend == 0 ? '무실적' : fmtMan(c.offer.minSpend),
                          style: const TextStyle(fontSize: 12))),
                      DataCell(Text(fmtKRW(c.offer.annualFee), style: const TextStyle(fontSize: 12))),
                      DataCell(SizedBox(
                        width: 280,
                        child: Text(c.offer.summary,
                            style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                      )),
                      DataCell(Text(fmtKRW(c.monthlyDiscount),
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary))),
                      DataCell(Text(
                        fmtKRW(c.annualNet),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: c.annualNet > 0 ? AppColors.emeraldDark : AppColors.inkMuted,
                        ),
                      )),
                    ]);
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '* 예상 할인액은 월별 할인 한도 및 전월실적 조건을 반영한 추정치이며, 실제 가맹점 업종 코드 및 카드사 약관에 따라 달라질 수 있습니다.',
                style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CardMetricRow extends StatelessWidget {
  const _CardMetricRow(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.inkSecondary)),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }
}

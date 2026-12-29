import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/card_gorilla_catalog.dart';
import '../models/analytics_summary.dart';
import '../services/analytics_service.dart';
import 'app_state_provider.dart';

final analyticsSummaryProvider = Provider<AnalyticsSummary>((ref) {
  final appState = ref.watch(cardFlowProvider);
  return AnalyticsService.computeAnalytics(appState.transactions, appState.config);
});

final savingsPlanProvider = Provider<SavingsPlanResult>((ref) {
  final appState = ref.watch(cardFlowProvider);
  final summary = ref.watch(analyticsSummaryProvider);
  return AnalyticsService.computeSavingsPlan(summary, appState.config);
});

final expectedStatementProvider = Provider<ExpectedStatementResult>((ref) {
  final appState = ref.watch(cardFlowProvider);
  final summary = ref.watch(analyticsSummaryProvider);
  final plan = ref.watch(savingsPlanProvider);
  return AnalyticsService.computeExpectedStatement(
    summary: summary,
    plan: plan,
    fixedItems: appState.fixedExpenses,
    config: appState.config,
    transactions: appState.transactions,
  );
});

final cardGorillaRecommendationsProvider = Provider<List<ScoredCardOffer>>((ref) {
  final summary = ref.watch(analyticsSummaryProvider);
  return scoreCardGorillaOffers(summary.catTotals, summary.totalBillDec);
});

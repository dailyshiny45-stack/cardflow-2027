import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'providers/app_state_provider.dart';
import 'providers/sync_provider.dart';
import 'screens/cards_tab.dart';
import 'screens/dashboard_tab.dart';
import 'screens/deposits_tab.dart';
import 'screens/expected_statement_tab.dart';
import 'screens/fixed_tab.dart';
import 'screens/installment_tab.dart';
import 'screens/savings_tab.dart';
import 'screens/spending_tab.dart';
import 'screens/sync_tab.dart';
import 'services/excel_export_service.dart';
import 'services/excel_parser_service.dart';
import 'widgets/add_transaction_dialog.dart';
import 'widgets/common_cards.dart';
import 'widgets/file_io_helper.dart';

class _NavItem {
  const _NavItem(this.label, this.shortLabel, this.icon);
  final String label;
  final String shortLabel;
  final IconData icon;
}

const List<_NavItem> _kNavItems = [
  _NavItem('대시보드', '대시보드', Icons.dashboard_rounded),
  _NavItem('예상 명세서', '예상명세서', Icons.receipt_long_rounded),
  _NavItem('할부·리볼빙', '할부', Icons.calendar_month_rounded),
  _NavItem('소비·장보기', '장보기', Icons.shopping_cart_rounded),
  _NavItem('2027 목돈·300만', '목돈·300', Icons.savings_rounded),
  _NavItem('월 고정지출 분류', '고정지출', Icons.layers_rounded),
  _NavItem('통장 입금 관리', '입금관리', Icons.account_balance_rounded),
  _NavItem('카드 추천', '카드추천', Icons.auto_awesome_rounded),
  _NavItem('드라이브 동기화', '동기화', Icons.cloud_sync_rounded),
];

class CardFlowApp extends StatelessWidget {
  const CardFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CardFlow 2027',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const CardFlowShell(),
    );
  }
}

class CardFlowShell extends ConsumerStatefulWidget {
  const CardFlowShell({super.key});

  @override
  ConsumerState<CardFlowShell> createState() => _CardFlowShellState();
}

class _CardFlowShellState extends ConsumerState<CardFlowShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pull latest iCloud/OneDrive changes whenever returning to foreground on iPhone/iPad/Windows
    if (state == AppLifecycleState.resumed) {
      ref.read(syncHubProvider.notifier).syncAllEnabled();
    }
  }

  Future<void> _handleRawCardFiles(List<RawUploadFile> rawFiles) async {
    if (rawFiles.isEmpty) return;
    final batch = ExcelParserService.parseCardFiles(rawFiles);
    final report = UploadStatusReport(
      succeeded: batch.succeeded
          .map((s) => UploadedFileSuccess(name: s.name, count: s.items.length))
          .toList(),
      failed: batch.failed
          .map((f) => UploadedFileFailure(name: f.name, reason: f.error ?? '파싱 실패'))
          .toList(),
      isTruncated: batch.isTruncated,
    );

    final notifier = ref.read(cardFlowProvider.notifier);
    if (batch.combined.isEmpty) {
      await notifier.setUploadReportOnly(report);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('파일에서 결제 내역을 찾지 못했습니다. 상단 오류 안내를 확인해 주세요.')),
        );
      }
      return;
    }

    final sourceName = batch.succeeded.length == 1
        ? '${batch.succeeded.first.name} (${batch.combined.length}건)'
        : '${batch.succeeded.first.name} 외 ${batch.succeeded.length - 1}개 (${batch.combined.length}건)';

    await notifier.replaceTransactionsFromUpload(
      combined: batch.combined,
      sourceName: sourceName,
      report: report,
    );
  }

  Future<void> _pickCardExcelFiles() async {
    final files = await FileIoHelper.pickExcelOrCsvFiles();
    await _handleRawCardFiles(files);
  }

  Widget _buildActiveTab(int index) {
    return switch (index) {
      0 => const DashboardTab(),
      1 => const ExpectedStatementTab(),
      2 => const InstallmentTab(),
      3 => const SpendingTab(),
      4 => const SavingsTab(),
      5 => const FixedTab(),
      6 => const DepositsTab(),
      7 => const CardsTab(),
      8 => const SyncTab(),
      _ => const DashboardTab(),
    };
  }

  @override
  Widget build(BuildContext context) {
    // Initialize sync hub listener once
    ref.watch(syncHubProvider);
    final appState = ref.watch(cardFlowProvider);
    final notifier = ref.read(cardFlowProvider.notifier);

    ref.listen<String?>(
      cardFlowProvider.select((s) => s.lastToast),
      (prev, next) {
        if (next != null && next != prev && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(next), duration: const Duration(seconds: 2)));
        }
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isDesktop = width >= 1100;
        final isTablet = width >= 720 && width < 1100;
        final useRail = isDesktop || isTablet;

        final headerActions = Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (useRail)
              FilledButton.icon(
                onPressed: _pickCardExcelFiles,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.upload_rounded, size: 16),
                label: const Text('엑셀 업로드 (무제한)'),
              )
            else
              IconButton.filled(
                onPressed: _pickCardExcelFiles,
                tooltip: '엑셀 업로드',
                style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                icon: const Icon(Icons.upload_rounded, size: 18),
              ),
            if (useRail)
              OutlinedButton.icon(
                onPressed: () async {
                  final bytes = ExcelExportService.buildSampleStatementXlsx();
                  await FileIoHelper.saveOrShareBytes(
                    bytes: bytes,
                    fileName: 'CardFlow_샘플_카드이용내역서.xlsx',
                  );
                },
                icon: const Icon(Icons.file_download_outlined, size: 16),
                label: const Text('샘플 엑셀', style: TextStyle(fontSize: 12)),
              ),
            if (useRail)
              OutlinedButton.icon(
                onPressed: () => showAddTransactionDialog(context, ref),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.emeraldDark,
                  backgroundColor: AppColors.emeraldSoft,
                  side: const BorderSide(color: Color(0xFFA7F3D0)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('내역 추가'),
              )
            else
              IconButton.outlined(
                onPressed: () => showAddTransactionDialog(context, ref),
                tooltip: '내역 추가',
                style: IconButton.styleFrom(
                  foregroundColor: AppColors.emeraldDark,
                  backgroundColor: AppColors.emeraldSoft,
                  side: const BorderSide(color: Color(0xFFA7F3D0)),
                ),
                icon: const Icon(Icons.add, size: 18),
              ),
          ],
        );

        final mainBody = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            useRail ? 24 : 14,
            16,
            useRail ? 24 : 14,
            28 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UploadDropBanner(
                    onPickFiles: _pickCardExcelFiles,
                    onDroppedFiles: _handleRawCardFiles,
                    onLoadSample: () => notifier.loadSampleData(),
                    onClearAll: () => notifier.clearAllTransactions(),
                    uploadReport: appState.uploadReport,
                    onDismissReport: () => notifier.dismissUploadReport(),
                  ),
                  const SizedBox(height: 16),
                  _buildActiveTab(appState.activeTabIndex),
                ],
              ),
            ),
          ),
        );

        return Scaffold(
          appBar: AppBar(
            toolbarHeight: useRail ? 64 : 68,
            titleSpacing: 12,
            title: Padding(
              padding: EdgeInsets.only(top: useRail ? 0 : 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.credit_card_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (useRail)
                          Row(
                            children: [
                              const Text(
                                'CardFlow 2027',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: PillBadge(
                                  text: appState.sourceName,
                                  bg: AppColors.surfaceMuted,
                                  fg: AppColors.inkSecondary,
                                  borderColor: AppColors.border,
                                ),
                              ),
                            ],
                          )
                        else ...[
                          const Text(
                            'CardFlow 2027',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            appState.sourceName,
                            style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        if (useRail)
                          const Text(
                            'iPhone · iPad · Windows 통합 카드 분석 · 2027 목돈 플래너 · 실시간 동기화',
                            style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              Padding(
                padding: EdgeInsets.only(right: 10, top: useRail ? 0 : 8),
                child: headerActions,
              ),
            ],
            bottom: useRail
                ? null
                : PreferredSize(
                    preferredSize: const Size.fromHeight(48),
                    child: Container(
                      height: 48,
                      alignment: Alignment.centerLeft,
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: AppColors.border)),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            for (var i = 0; i < _kNavItems.length; i++) ...[
                              ChoiceChip(
                                selected: appState.activeTabIndex == i,
                                showCheckmark: false,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                                label: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _kNavItems[i].icon,
                                      size: 15,
                                      color: appState.activeTabIndex == i
                                          ? Colors.white
                                          : AppColors.inkSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _kNavItems[i].label,
                                      softWrap: false,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: appState.activeTabIndex == i
                                            ? Colors.white
                                            : AppColors.inkSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                selectedColor: AppColors.inkPrimary,
                                backgroundColor: AppColors.surfaceMuted,
                                side: BorderSide.none,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                                onSelected: (_) => notifier.setActiveTab(i),
                              ),
                              if (i < _kNavItems.length - 1) const SizedBox(width: 6),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          body: SafeArea(
            top: false,
            child: useRail
                ? Row(
                    children: [
                      NavigationRail(
                        extended: isDesktop,
                        minExtendedWidth: 210,
                        selectedIndex: appState.activeTabIndex,
                        onDestinationSelected: notifier.setActiveTab,
                        backgroundColor: AppColors.surface,
                        indicatorColor: AppColors.primarySoft,
                        selectedIconTheme: const IconThemeData(color: AppColors.primary),
                        selectedLabelTextStyle: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                        unselectedLabelTextStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSecondary,
                        ),
                        destinations: _kNavItems
                            .map(
                              (item) => NavigationRailDestination(
                                icon: Icon(item.icon, size: 20),
                                label: Text(isDesktop ? item.label : item.shortLabel),
                              ),
                            )
                            .toList(),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: mainBody),
                    ],
                  )
                : mainBody,
          ),
        );
      },
    );
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../providers/app_state_provider.dart';
import '../services/excel_parser_service.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.backgroundColor = AppColors.surface,
    this.borderColor = AppColors.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: padding,
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    this.badgeText,
    this.badgeBg = AppColors.surfaceMuted,
    this.badgeFg = AppColors.inkSecondary,
    this.valueColor = AppColors.inkPrimary,
    this.subtitleColor = AppColors.inkMuted,
    this.backgroundColor = AppColors.surface,
    this.borderColor = AppColors.border,
  });

  final String label;
  final String value;
  final String subtitle;
  final String? badgeText;
  final Color badgeBg;
  final Color badgeFg;
  final Color valueColor;
  final Color subtitleColor;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.all(14),
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: subtitleColor),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class PillBadge extends StatelessWidget {
  const PillBadge({
    super.key,
    required this.text,
    this.bg = AppColors.primarySoft,
    this.fg = AppColors.primaryDark,
    this.borderColor,
  });

  final String text;
  final Color bg;
  final Color fg;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class BrandBadge extends StatelessWidget {
  const BrandBadge({super.key, required this.brand});
  final String brand;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (brand) {
      '넥슨' => (const Color(0xFFF3E8FF), const Color(0xFF6B21A8)),
      '쿠팡' => (AppColors.roseSoft, AppColors.roseDark),
      '배민' => (const Color(0xFFCCFBF1), const Color(0xFF0F766E)),
      '컬리' => (const Color(0xFFEDE9FE), const Color(0xFF5B21B6)),
      '외식' => (AppColors.amberSoft, AppColors.amberDark),
      _ => (AppColors.surfaceMuted, AppColors.inkSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        brand,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// Responsive grid with clean multi-column layout on iPhone / iPad / Windows without overflow.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.mobileCols = 1,
    this.tabletCols = 2,
    this.desktopCols = 4,
    this.spacing = 12,
  });

  final List<Widget> children;
  final int mobileCols;
  final int tabletCols;
  final int desktopCols;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1024
            ? desktopCols
            : w >= 600
                ? tabletCols
                : mobileCols;

        if (cols <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1) SizedBox(height: spacing),
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final slice = children.sublist(
            i,
            (i + cols > children.length) ? children.length : i + cols,
          );
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = 0; j < cols; j++) ...[
                  Expanded(
                    child: j < slice.length ? slice[j] : const SizedBox.shrink(),
                  ),
                  if (j < cols - 1) SizedBox(width: spacing),
                ],
              ],
            ),
          );
          if (i + cols < children.length) {
            rows.add(SizedBox(height: spacing));
          }
        }
        return Column(children: rows);
      },
    );
  }
}

/// Split row that renders side-by-side on iPad/Windows (>= 900px) and stacked on iPhone.
class ResponsiveTwoPane extends StatelessWidget {
  const ResponsiveTwoPane({
    super.key,
    required this.left,
    required this.right,
    this.leftFlex = 5,
    this.rightFlex = 7,
    this.breakpoint = 900,
    this.spacing = 16,
  });

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;
  final double breakpoint;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= breakpoint) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: leftFlex, child: left),
              SizedBox(width: spacing),
              Expanded(flex: rightFlex, child: right),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            left,
            SizedBox(height: spacing),
            right,
          ],
        );
      },
    );
  }
}

/// Drag-and-drop (Windows/iPadOS) + tap Excel upload banner with Sample & Clear actions.
class UploadDropBanner extends StatefulWidget {
  const UploadDropBanner({
    super.key,
    required this.onPickFiles,
    required this.onDroppedFiles,
    required this.onLoadSample,
    required this.onClearAll,
    this.uploadReport,
    required this.onDismissReport,
  });

  final VoidCallback onPickFiles;
  final Future<void> Function(List<RawUploadFile> files) onDroppedFiles;
  final VoidCallback onLoadSample;
  final VoidCallback onClearAll;
  final UploadStatusReport? uploadReport;
  final VoidCallback onDismissReport;

  @override
  State<UploadDropBanner> createState() => _UploadDropBannerState();
}

class _UploadDropBannerState extends State<UploadDropBanner> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropTarget(
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          onDragDone: (details) async {
            setState(() => _dragging = false);
            final rawFiles = <RawUploadFile>[];
            for (final xf in details.files) {
              try {
                Uint8List bytes;
                if (xf.path.isNotEmpty && File(xf.path).existsSync()) {
                  bytes = await File(xf.path).readAsBytes();
                } else {
                  bytes = await xf.readAsBytes();
                }
                rawFiles.add(RawUploadFile(name: xf.name, bytes: bytes));
              } catch (_) {}
            }
            if (rawFiles.isNotEmpty) {
              await widget.onDroppedFiles(rawFiles);
            }
          },
          child: InkWell(
            onTap: widget.onPickFiles,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _dragging ? const Color(0xFFDBEAFE) : const Color(0xFFF0F7FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _dragging ? AppColors.primary : const Color(0xFFBFDBFE),
                  width: 1.5,
                ),
              ),
              child: LayoutBuilder(
                builder: (context, c) {
                  final compact = c.maxWidth < 640;
                  final info = Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDBEAFE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.upload_file_rounded, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '카드사 이용내역서 엑셀(.xlsx, .xls, .csv) 최대 10개 동시 업로드',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.inkPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Windows·iPad 드래그 앤 드롭 또는 탭하여 선택 · 일시불/할부/리볼빙 자동 분류 및 2027 목돈 계산',
                              style: TextStyle(fontSize: 11.5, color: AppColors.inkSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  final actions = Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton(
                        onPressed: widget.onClearAll,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.roseDark,
                          side: const BorderSide(color: Color(0xFFFECDD3)),
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        child: const Text('전체 초기화'),
                      ),
                      OutlinedButton(
                        onPressed: widget.onLoadSample,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.inkPrimary,
                          side: const BorderSide(color: AppColors.border),
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        child: const Text('샘플 불러오기'),
                      ),
                    ],
                  );

                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        info,
                        const SizedBox(height: 10),
                        actions,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: info),
                      const SizedBox(width: 12),
                      actions,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (widget.uploadReport != null) ...[
          const SizedBox(height: 10),
          _UploadReportBanner(
            report: widget.uploadReport!,
            onDismiss: widget.onDismissReport,
          ),
        ],
      ],
    );
  }
}

class _UploadReportBanner extends StatelessWidget {
  const _UploadReportBanner({
    required this.report,
    required this.onDismiss,
  });

  final UploadStatusReport report;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ok = report.succeeded.length;
    final fail = report.failed.length;
    final accent = (ok > 0 && fail == 0)
        ? AppColors.emerald
        : (ok > 0 ? AppColors.amber : AppColors.rose);
    final bg = (ok > 0 && fail == 0)
        ? AppColors.emeraldSoft
        : (ok > 0 ? AppColors.amberSoft : AppColors.roseSoft);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '업로드 결과: 성공 $ok개${fail > 0 ? ' · 실패 $fail개' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkPrimary,
                  ),
                ),
                if (report.succeeded.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: report.succeeded
                        .map(
                          (s) => PillBadge(
                            text: '✓ ${s.name} (${s.count}건)',
                            bg: Colors.white,
                            fg: AppColors.emeraldDark,
                            borderColor: const Color(0xFFA7F3D0),
                          ),
                        )
                        .toList(),
                  ),
                ],
                for (final f in report.failed) ...[
                  const SizedBox(height: 4),
                  Text(
                    '• ${f.name}: ${f.reason}',
                    style: const TextStyle(fontSize: 11.5, color: AppColors.roseDark),
                  ),
                ],
                if (report.isTruncated) ...[
                  const SizedBox(height: 4),
                  const Text(
                    '• 최대 10개 파일까지만 처리되었습니다.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.amberDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

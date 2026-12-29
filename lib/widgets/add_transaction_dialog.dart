import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/categories.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state_provider.dart';

Future<void> showAddTransactionDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _AddTransactionDialog(ref: ref),
  );
}

class _AddTransactionDialog extends StatefulWidget {
  const _AddTransactionDialog({required this.ref});
  final WidgetRef ref;

  @override
  State<_AddTransactionDialog> createState() => _AddTransactionDialogState();
}

class _AddTransactionDialogState extends State<_AddTransactionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _dateCtrl = TextEditingController(text: '2026-12-22');
  final _cardCtrl = TextEditingController(text: '신한카드');
  final _merchantCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _instTotalCtrl = TextEditingController(text: '6');
  final _instCurrentCtrl = TextEditingController(text: '1');

  String _payType = '일시불';
  String _category = '장보기/마트';
  bool _isRecurring = false;

  @override
  void dispose() {
    _dateCtrl.dispose();
    _cardCtrl.dispose();
    _merchantCtrl.dispose();
    _amountCtrl.dispose();
    _instTotalCtrl.dispose();
    _instCurrentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amountLabel = _payType == '할부'
        ? '월 할부 청구액 (원)'
        : _payType == '리볼빙'
            ? '리볼빙 이월 잔액 (원)'
            : '결제 금액 (원)';

    return AlertDialog(
      title: const Text(
        '카드 이용내역 직접 추가',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _dateCtrl,
                        decoration: const InputDecoration(labelText: '이용일 (YYYY-MM-DD)'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? '필수' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _cardCtrl,
                        decoration: const InputDecoration(labelText: '카드명'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? '필수' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _merchantCtrl,
                  decoration: const InputDecoration(
                    labelText: '가맹점명',
                    hintText: '예: 이마트 용산점, 쿠팡, 넷플릭스',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? '가맹점명을 입력하세요' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _payType,
                        decoration: const InputDecoration(labelText: '결제유형'),
                        items: kPayTypes
                            .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                            .toList(),
                        onChanged: (v) => setState(() => _payType = v ?? '일시불'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _category,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: '카테고리'),
                        items: kCardCategories
                            .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setState(() => _category = v ?? '쇼핑'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: amountLabel,
                    hintText: '예: 55000',
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').replaceAll(',', '').trim());
                    if (n == null || n <= 0) return '올바른 금액을 입력하세요';
                    return null;
                  },
                ),
                if (_payType == '할부') ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.amberSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _instTotalCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: '총 할부개월'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _instCurrentCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: '현재 회차 (2026.12)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: _isRecurring,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    '매달 반복되는 정기 소비(고정비/구독)로 표시',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  onChanged: (v) => setState(() => _isRecurring = v ?? false),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () async {
            if (!_formKey.currentState!.validate()) return;
            final amt = int.parse(_amountCtrl.text.replaceAll(',', '').trim());
            final instTotal = int.tryParse(_instTotalCtrl.text.trim()) ?? 6;
            final instCurrent = int.tryParse(_instCurrentCtrl.text.trim()) ?? 1;
            await widget.ref.read(cardFlowProvider.notifier).addTransaction(
                  date: _dateCtrl.text.trim(),
                  cardName: _cardCtrl.text.trim(),
                  merchant: _merchantCtrl.text.trim(),
                  category: _category,
                  payType: _payType,
                  amount: amt,
                  instTotal: instTotal,
                  instCurrent: instCurrent,
                  isRecurring: _isRecurring,
                );
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('저장하기'),
        ),
      ],
    );
  }
}

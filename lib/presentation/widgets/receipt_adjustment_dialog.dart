import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ReceiptPayerOption {
  final int? contactId;
  final String name;

  const ReceiptPayerOption(this.contactId, this.name);

  String get key => contactId == null ? 'you' : 'contact:$contactId';
}

class ReceiptAdjustmentResult {
  final int input;
  final String discountMode;
  final int? checkoutPayerContactId;
  final bool checkoutPayerChosen;

  const ReceiptAdjustmentResult({
    required this.input,
    required this.discountMode,
    required this.checkoutPayerContactId,
    required this.checkoutPayerChosen,
  });
}

class ReceiptAdjustmentDialog extends StatefulWidget {
  final bool isDiscount;
  final int initialInput;
  final String initialMode;
  final int? initialPayerContactId;
  final bool initialPayerChosen;
  final bool requirePayer;
  final bool showOldGstReminder;
  final List<ReceiptPayerOption> payerOptions;
  final String? Function(int, String, int?, bool) validate;

  const ReceiptAdjustmentDialog({
    super.key,
    required this.isDiscount,
    required this.initialInput,
    required this.initialMode,
    required this.initialPayerContactId,
    required this.initialPayerChosen,
    required this.requirePayer,
    required this.showOldGstReminder,
    required this.payerOptions,
    required this.validate,
  });

  @override
  State<ReceiptAdjustmentDialog> createState() =>
      _ReceiptAdjustmentDialogState();
}

class _ReceiptAdjustmentDialogState extends State<ReceiptAdjustmentDialog> {
  late final TextEditingController _amountController;
  late String _mode;
  String? _payerKey;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _amountController = TextEditingController(
      text: widget.initialInput == 0
          ? ''
          : (widget.initialInput / 100).toStringAsFixed(2),
    );
    if (widget.initialPayerChosen) {
      final key = widget.initialPayerContactId == null
          ? 'you'
          : 'contact:${widget.initialPayerContactId}';
      if (widget.payerOptions.any((option) => option.key == key)) {
        _payerKey = key;
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int? get _payerId => _payerKey == null || _payerKey == 'you'
      ? null
      : int.parse(_payerKey!.substring('contact:'.length));

  void _submit({required bool remove}) {
    final tr = AppLocalizations.of(context)!;
    final input = remove
        ? 0
        : SplitBillAllocation.parsePaise(_amountController.text.trim());
    if (input == null || (!remove && input <= 0)) {
      setState(() => _error = tr.enterAmount);
      return;
    }
    final chosen = widget.requirePayer
        ? _payerKey != null
        : widget.initialPayerChosen;
    final payer = widget.requirePayer ? _payerId : widget.initialPayerContactId;
    final error = widget.validate(input, _mode, payer, chosen);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      ReceiptAdjustmentResult(
        input: input,
        discountMode: _mode,
        checkoutPayerContactId: payer,
        checkoutPayerChosen: chosen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final fieldBorderSide =
        theme.inputDecorationTheme.enabledBorder?.borderSide ??
        BorderSide(color: colorScheme.outline);
    final selectedBorderSide =
        theme.inputDecorationTheme.focusedBorder?.borderSide ??
        BorderSide(color: colorScheme.primary);
    return AlertDialog(
      scrollable: true,
      title: Text(widget.isDiscount ? tr.discountAmount : tr.gstAmount),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isDiscount) ...[
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('₹'),
                  selected: _mode == SplitExpenseModel.discountAmount,
                  side: _mode == SplitExpenseModel.discountAmount
                      ? selectedBorderSide
                      : fieldBorderSide,
                  onSelected: (_) {
                    if (_mode == SplitExpenseModel.discountAmount) return;
                    setState(() {
                      _mode = SplitExpenseModel.discountAmount;
                      _amountController.clear();
                      _error = null;
                    });
                  },
                ),
                ChoiceChip(
                  label: const Text('%'),
                  selected: _mode == SplitExpenseModel.discountPercent,
                  side: _mode == SplitExpenseModel.discountPercent
                      ? selectedBorderSide
                      : fieldBorderSide,
                  onSelected: (_) {
                    if (_mode == SplitExpenseModel.discountPercent) return;
                    setState(() {
                      _mode = SplitExpenseModel.discountPercent;
                      _amountController.clear();
                      _error = null;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          TextFormField(
            key: ValueKey(
              widget.isDiscount
                  ? _mode == SplitExpenseModel.discountPercent
                        ? 'group-discount-percent'
                        : 'group-discount-amount'
                  : 'group-gst',
            ),
            controller: _amountController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: tr.amount,
              prefixText:
                  !widget.isDiscount ||
                      _mode == SplitExpenseModel.discountAmount
                  ? '₹ '
                  : null,
              suffixText:
                  widget.isDiscount &&
                      _mode == SplitExpenseModel.discountPercent
                  ? '%'
                  : null,
              errorText: _error,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
            ],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onFieldSubmitted: (_) => _submit(remove: false),
          ),
          if (widget.requirePayer) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey('group-adjustment-payer'),
              initialValue: _payerKey,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr.checkoutPayer),
              hint: Text(tr.selectPayer),
              items: [
                for (final option in widget.payerOptions)
                  DropdownMenuItem(
                    value: option.key,
                    child: Text(
                      option.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _payerKey = value;
                _error = null;
              }),
            ),
          ],
          if (widget.showOldGstReminder) ...[
            const SizedBox(height: 10),
            Text(
              tr.oldGstBillReminder,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
      actions: [
        if (widget.initialInput > 0)
          TextButton(
            onPressed: () => _submit(remove: true),
            child: Text(widget.isDiscount ? tr.removeDiscount : tr.removeGst),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr.cancel),
        ),
        FilledButton(
          onPressed: () => _submit(remove: false),
          child: Text(tr.apply),
        ),
      ],
    );
  }
}

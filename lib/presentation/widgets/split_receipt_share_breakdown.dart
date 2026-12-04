import 'package:borrow_ledger/core/utils/currency_formatter.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_breakdown.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class SplitReceiptShareBreakdown extends StatefulWidget {
  final List<SplitPersonReceiptBreakdown> rows;
  final Map<int, String> participantNames;

  const SplitReceiptShareBreakdown({
    super.key,
    required this.rows,
    required this.participantNames,
  });

  @override
  State<SplitReceiptShareBreakdown> createState() =>
      _SplitReceiptShareBreakdownState();
}

class _SplitReceiptShareBreakdownState
    extends State<SplitReceiptShareBreakdown> {
  bool _expanded = false;

  String _money(int paise) =>
      CurrencyFormatter.format(SplitBillAllocation.toRupees(paise));

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          key: const ValueKey('receipt-share-breakdown-toggle'),
          onPressed: () => setState(() => _expanded = !_expanded),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            minimumSize: const Size(0, 48),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                size: 18,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  _expanded
                      ? tr.hideShareCalculation
                      : tr.seeHowSharesCalculated,
                ),
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: _expanded
              ? Column(
                  children: [
                    for (var index = 0; index < widget.rows.length; index++)
                      _buildPersonRow(widget.rows[index], index, tr, color),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildPersonRow(
    SplitPersonReceiptBreakdown row,
    int index,
    AppLocalizations tr,
    ColorScheme color,
  ) {
    final name = row.contactId == null
        ? tr.you
        : widget.participantNames[row.contactId] ?? tr.unknown;
    return Padding(
      key: ValueKey('receipt-share-breakdown-person-$index'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _money(row.totalPaise),
                  textAlign: TextAlign.end,
                  softWrap: true,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 5,
            runSpacing: 2,
            children: [
              Text('${tr.receiptItems} ${_money(row.itemsPaise)}'),
              if (row.discountPaise > 0)
                Text('− ${tr.discountAmount} ${_money(row.discountPaise)}'),
              if (row.gstPaise > 0)
                Text('+ ${tr.gstAmount} ${_money(row.gstPaise)}'),
            ],
          ),
          if (index < widget.rows.length - 1)
            Divider(height: 10, color: color.outlineVariant),
        ],
      ),
    );
  }
}

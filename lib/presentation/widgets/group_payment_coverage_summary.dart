import 'package:borrow_ledger/core/theme/app_theme.dart';
import 'package:borrow_ledger/core/utils/currency_formatter.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import 'app_dialog_components.dart';

class GroupPaymentCoverageSummary extends StatelessWidget {
  final double totalAmount;
  final double paidByUser;
  final double paidByOthers;

  const GroupPaymentCoverageSummary({
    super.key,
    required this.totalAmount,
    required this.paidByUser,
    required this.paidByOthers,
  });

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final remaining = totalAmount - paidByUser - paidByOthers;
    final isBalanced = totalAmount > 0 && remaining.abs() <= 0.01;
    final isOver = remaining < -0.01;
    final hasMismatch = remaining.abs() > 0.01;
    final statusColor = !hasMismatch
        ? totalAmount > 0
              ? AppTheme.successColor
              : colorScheme.onSurfaceVariant
        : isOver
        ? colorScheme.error
        : AppTheme.warningColor;

    return AppDialogNotice(
      color: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 7,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isBalanced
                        ? Icons.check_circle_outline_rounded
                        : Icons.account_balance_wallet_outlined,
                    size: 16,
                    color: statusColor,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${tr.paidBy}:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              _CoverageChip(
                label: tr.you,
                value: paidByUser,
                color: colorScheme.primary,
              ),
              _CoverageChip(
                label: tr.others,
                value: paidByOthers,
                color: colorScheme.secondary,
              ),
            ],
          ),
          if (hasMismatch) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.error_outline_rounded, size: 15, color: statusColor),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    isOver
                        ? tr.paymentOverBy(
                            CurrencyFormatter.format(remaining.abs()),
                          )
                        : tr.paymentLeft(CurrencyFormatter.format(remaining)),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CoverageChip extends StatelessWidget {
  final String label;
  final double value;
  final Color color;

  const _CoverageChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Text(
        '$label ${CurrencyFormatter.format(value)}',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface,
        ),
      ),
    );
  }
}

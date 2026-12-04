import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/data/models/contact_activity_item.dart';
import 'package:borrow_ledger/data/models/contact_settlement_model.dart';
import 'package:borrow_ledger/data/models/transaction_model.dart';

/// Classifies generated group rows by their source, rather than their sign.
/// A participation row records context and must never change statement totals.
class StatementExportActivity {
  static const historyPrefix = 'Split history: ';
  static const paymentPrefix = 'Group payment: ';

  static bool isGroupParticipation(TransactionModel transaction) =>
      transaction.category == AppConstants.categorySplit &&
      transaction.sourceType == AppConstants.sourceTypeSplit &&
      transaction.description?.startsWith(historyPrefix) == true;

  static bool isGroupPayment(TransactionModel transaction) =>
      transaction.category == AppConstants.categorySplit &&
      transaction.sourceType == AppConstants.sourceTypeSplit &&
      transaction.isSettlement &&
      transaction.description?.startsWith(paymentPrefix) == true;

  static bool isInformationalGroupRow(TransactionModel transaction) =>
      isGroupParticipation(transaction) || isGroupPayment(transaction);

  static bool hasCashSettlement(ContactSettlementModel settlement) =>
      (settlement.netAmount * 100).round() != 0;

  static String groupTitle(TransactionModel transaction) {
    final description = transaction.description ?? '';
    final prefix = isGroupParticipation(transaction)
        ? historyPrefix
        : paymentPrefix;
    return description.startsWith(prefix)
        ? description.substring(prefix.length).trim()
        : description.trim();
  }

  static int sumByTypePaise(List<ContactActivityItem> items, String type) {
    var sum = 0;
    for (final item in items) {
      final settlement = item.settlement;
      if (settlement != null) {
        if (!hasCashSettlement(settlement)) continue;
        final matches =
            (type == AppConstants.typeBorrow && settlement.isReceive) ||
            (type == AppConstants.typeLend && settlement.isPay);
        if (matches) sum += (settlement.netAmount * 100).round();
        continue;
      }
      final transaction = item.transaction;
      if (transaction == null ||
          isInformationalGroupRow(transaction) ||
          transaction.type != type) {
        continue;
      }
      sum += (transaction.amount * 100).round();
    }
    return sum;
  }
}

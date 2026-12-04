import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/statement_export_activity.dart';
import 'package:borrow_ledger/data/models/contact_activity_item.dart';
import 'package:borrow_ledger/data/models/contact_settlement_model.dart';
import 'package:borrow_ledger/data/models/transaction_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime(2026, 12, 3);

  TransactionModel transaction({
    required String type,
    required double amount,
    String category = AppConstants.categoryCash,
    String? description,
    String? sourceType,
    bool isSettlement = false,
  }) => TransactionModel(
    type: type,
    category: category,
    contactId: 1,
    amount: amount,
    date: date,
    description: description,
    sourceType: sourceType,
    isSettlement: isSettlement,
  );

  test('group history rows remain visible without changing balance totals', () {
    final participation = transaction(
      type: AppConstants.typeLend,
      amount: 50,
      category: AppConstants.categorySplit,
      description: 'Split history: Lunch',
      sourceType: AppConstants.sourceTypeSplit,
    );
    final payment = transaction(
      type: AppConstants.typeBorrow,
      amount: 10,
      category: AppConstants.categorySplit,
      description: 'Group payment: Lunch',
      sourceType: AppConstants.sourceTypeSplit,
      isSettlement: true,
    );
    final receive = ContactSettlementModel(
      contactId: 1,
      netAmount: 30,
      direction: AppConstants.typeLend,
      date: date,
    );
    final pay = ContactSettlementModel(
      contactId: 1,
      netAmount: 5,
      direction: AppConstants.typeBorrow,
      date: date,
    );
    final items = [
      ContactActivityItem.transaction(
        transaction(type: AppConstants.typeLend, amount: 100),
      ),
      ContactActivityItem.transaction(
        transaction(type: AppConstants.typeBorrow, amount: 20),
      ),
      ContactActivityItem.transaction(participation),
      ContactActivityItem.transaction(payment),
      ContactActivityItem.settlement(receive),
      ContactActivityItem.settlement(pay),
    ];
    expect(StatementExportActivity.groupTitle(participation), 'Lunch');
    expect(StatementExportActivity.groupTitle(payment), 'Lunch');
    expect(
      StatementExportActivity.sumByTypePaise(items, AppConstants.typeLend),
      10500,
    );
    expect(
      StatementExportActivity.sumByTypePaise(items, AppConstants.typeBorrow),
      5000,
    );
    final onePaisa = ContactSettlementModel(
      contactId: 1,
      netAmount: 0.01,
      direction: AppConstants.typeLend,
      date: date,
    );
    expect(StatementExportActivity.hasCashSettlement(onePaisa), isTrue);
    expect(
      StatementExportActivity.sumByTypePaise([
        ContactActivityItem.settlement(onePaisa),
      ], AppConstants.typeBorrow),
      1,
    );
  });
}

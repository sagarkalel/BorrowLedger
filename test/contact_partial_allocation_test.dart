import 'dart:io';

import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/data/database/database_helper.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:borrow_ledger/data/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('contact_allocation_');
    await DatabaseHelper().openForTesting('${directory.path}/ledger.db');
  });
  tearDown(() async {
    await DatabaseHelper().closeForTesting();
    await directory.delete(recursive: true);
  });

  test(
    'custom payment selects a positive edge despite negative split net',
    () async {
      final db = await DatabaseHelper().database;
      final date = DateTime(2026, 11, 5);
      final timestamp = date.toIso8601String();
      final contactId = await db.insert('contacts', {
        'name': 'Aadarsh',
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      await db.insert('transactions', {
        'type': AppConstants.typeLend,
        'transaction_category': AppConstants.categoryCash,
        'contact_id': contactId,
        'amount': 200.0,
        'date': timestamp,
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      final splits = SplitRepository();
      final transactions = TransactionRepository();
      Future<int> addSplit(
        String title,
        double total,
        double userPaid,
        double share,
        double contactPaid,
      ) => splits.createSplitWithParticipants(
        SplitExpenseModel(
          title: title,
          totalAmount: total,
          paidByUser: userPaid,
          date: date,
          status: AppConstants.statusPending,
        ),
        [
          SplitParticipantModel(
            splitId: 0,
            contactId: contactId,
            shareAmount: share,
            expensePaid: contactPaid,
            status: AppConstants.statusPending,
          ),
        ],
      );

      await addSplit('You owe', 100, 0, 0, 100);
      final positiveSplitId = await addSplit('They owe', 50, 50, 50, 0);
      final before = await transactions.getContactActivityStats(contactId);
      expect(before['split_net_balance'], -50);
      expect(before['net_balance'], 150);
      final preview = await transactions.getContactSettlementPreview(contactId);
      final selected = preview.components.singleWhere(
        (component) => component.splitId == positiveSplitId,
      );
      expect(selected.balanceSign, 1);
      expect(selected.remainingPaise, 5000);

      final partialDate = DateTime(2026, 10, 31);
      final partial = await transactions.settleContactBalance(
        contactId: contactId,
        settleFull: false,
        amount: 30,
        paymentDescription: 'Received cash',
        offsetDescription: 'Offset',
        date: partialDate,
        expectedPreviewToken: preview.token,
        directAllocationPaise: 0,
        obligationAllocationsPaise: {selected.obligationId: 3000},
      );

      final after = (await splits.getSplitById(positiveSplitId))!;
      expect(after.obligations!.single.paidPaise, 3000);
      expect(after.obligations!.single.remainingPaise, 2000);
      final stats = await transactions.getContactActivityStats(contactId);
      expect(stats['split_net_balance'], -80);
      expect(stats['net_balance'], 120);
      final effects = await db.query(
        'contact_settlement_effects',
        where: 'split_obligation_id = ?',
        whereArgs: [selected.obligationId],
      );
      expect(effects.single['amount'], 30);
      final partialEvents = await db.query(
        'split_payment_events',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: ['contact_settlement', partial.settlementId],
      );
      expect(partialEvents.single['date'], partialDate.toIso8601String());

      final fullDate = DateTime(2026, 10, 30);
      final full = await transactions.settleContactBalance(
        contactId: contactId,
        settleFull: true,
        amount: 120,
        paymentDescription: 'Received cash',
        offsetDescription: 'Offset',
        date: fullDate,
      );
      final fullEvents = await db.query(
        'split_payment_events',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: ['contact_settlement', full.settlementId],
      );
      expect(fullEvents.length, 2);
      expect(
        fullEvents.every(
          (event) => event['date'] == fullDate.toIso8601String(),
        ),
        isTrue,
      );
    },
  );

  test(
    'peer-only review is flagged even when contact balance is zero',
    () async {
      final db = await DatabaseHelper().database;
      const timestamp = '2026-11-05T10:00:00.000';
      final contactId = await db.insert('contacts', {
        'name': 'Angat',
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      final splitId = await db.insert('split_expenses', {
        'title': 'Old lunch',
        'total_amount': 100.0,
        'paid_by_user': 0.0,
        'date': timestamp,
        'status': 'pending',
        'settlement_mode': SplitExpenseModel.reviewRequiredSettlement,
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      await db.insert('split_participants', {
        'split_id': splitId,
        'contact_id': contactId,
        'share_amount': 50.0,
        'expense_paid': 0.0,
      });
      final stats = await TransactionRepository().getContactActivityStats(
        contactId,
      );
      expect(stats['net_balance'], 0);
      expect(stats['unverified_split_net_balance'], 0);
      expect(stats['unverified_split_count'], 1);
    },
  );
}

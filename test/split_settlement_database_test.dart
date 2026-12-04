import 'dart:convert';
import 'dart:io';

import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_obligation_calculator.dart';
import 'package:borrow_ledger/core/utils/statement_export_activity.dart';
import 'package:borrow_ledger/data/database/database_helper.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/models/transaction_model.dart';
import 'package:borrow_ledger/data/repositories/contact_repository.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:borrow_ledger/data/repositories/transaction_repository.dart';
import 'package:borrow_ledger/presentation/widgets/settings_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late SplitRepository splits;
  late TransactionRepository transactions;
  late int splitId;
  late int shoyebId;
  late int angatId;
  late int aadarshId;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'borrowledger_settlement_',
    );
    await DatabaseHelper().openForTesting('${directory.path}/ledger.db');
    final db = await DatabaseHelper().database;
    final now = DateTime(2026, 11, 5).toIso8601String();
    Future<int> contact(String name) => db.insert('contacts', {
      'name': name,
      'created_at': now,
      'updated_at': now,
    });
    shoyebId = await contact('Shoyeb');
    angatId = await contact('Angat');
    aadarshId = await contact('Aadarsh');
    splits = SplitRepository();
    transactions = TransactionRepository();
    splitId = await splits.createSplitWithParticipants(
      SplitExpenseModel(
        title: 'Lunch',
        totalAmount: 400,
        paidByUser: 0,
        date: DateTime(2026, 11, 5),
        status: AppConstants.statusPending,
      ),
      [
        SplitParticipantModel(
          splitId: 0,
          contactId: shoyebId,
          shareAmount: 100,
          status: AppConstants.statusPending,
        ),
        SplitParticipantModel(
          splitId: 0,
          contactId: angatId,
          shareAmount: 100,
          status: AppConstants.statusPending,
        ),
        SplitParticipantModel(
          splitId: 0,
          contactId: aadarshId,
          shareAmount: 100,
          expensePaid: 400,
          status: AppConstants.statusPending,
        ),
      ],
    );
  });

  tearDown(() async {
    await DatabaseHelper().closeForTesting();
    await directory.delete(recursive: true);
  });

  test('ledger export excludes participation from financial totals', () async {
    final start = DateTime(2026, 11, 5);
    final end = DateTime.now().add(const Duration(days: 1));
    final obligation = (await splits.getSplitById(
      splitId,
    ))!.obligations!.singleWhere((item) => item.fromParticipantId == null);
    await splits.recordObligationPayment(obligation.id!, 1000);

    final snapshot = await transactions.getLedgerStatementSnapshot(start, end);
    final activities = snapshot.activities;
    final participation = activities
        .where((item) => item.transaction != null)
        .map((item) => item.transaction!)
        .where(StatementExportActivity.isGroupParticipation)
        .toList();
    expect(participation, isNotEmpty);
    expect(participation.every((item) => !item.isSettlement), isTrue);

    final opening = snapshot.openingBalance;
    final closing = await transactions.getLedgerOpeningBalanceBefore(
      end.add(const Duration(milliseconds: 1)),
    );
    final periodNet =
        (StatementExportActivity.sumByTypePaise(
              activities,
              AppConstants.typeLend,
            ) -
            StatementExportActivity.sumByTypePaise(
              activities,
              AppConstants.typeBorrow,
            )) /
        100;
    expect(opening + periodNet, closing);

    final contactSnapshot = await transactions.getContactStatementSnapshot(
      aadarshId,
      start,
      end,
    );
    final contactClosing = await transactions.getContactOpeningBalanceBefore(
      aadarshId,
      end.add(const Duration(milliseconds: 1)),
    );
    final contactNet =
        (StatementExportActivity.sumByTypePaise(
              contactSnapshot.activities,
              AppConstants.typeLend,
            ) -
            StatementExportActivity.sumByTypePaise(
              contactSnapshot.activities,
              AppConstants.typeBorrow,
            )) /
        100;
    expect(contactSnapshot.openingBalance + contactNet, contactClosing);
  });

  test(
    'contact payment clears only You to Aadarsh and progress is 100/300',
    () async {
      final before = (await splits.getSplitById(splitId))!;
      expect(before.obligations!.length, 3);
      expect(
        before.obligations!.fold<int>(0, (sum, o) => sum + o.amountPaise),
        30000,
      );

      await transactions.settleContactBalance(
        contactId: aadarshId,
        settleFull: true,
        amount: 100,
        paymentDescription: 'Cash payment',
        offsetDescription: 'Offset',
      );

      final after = (await splits.getSplitById(splitId))!;
      final obligations = after.obligations!;
      expect(obligations.fold<int>(0, (sum, o) => sum + o.paidPaise), 10000);
      expect(
        obligations
            .singleWhere((o) => o.fromParticipantId == null)
            .remainingPaise,
        0,
      );
      expect(obligations.where((o) => o.remainingPaise == 10000).length, 2);
      expect(after.status, AppConstants.statusPending);
      final stats = await transactions.getContactActivityStats(aadarshId);
      expect(stats['net_balance'], 0);
      final shoyeb = await transactions.getContactActivity(shoyebId);
      expect(shoyeb.single.isSettlement, false);
      expect(shoyeb.single.description, 'Split history: Lunch');

      await splits.syncSplitTransactions(splitId);
      final again = (await splits.getSplitById(splitId))!;
      expect(
        again.obligations!.fold<int>(0, (sum, o) => sum + o.paidPaise),
        10000,
      );
    },
  );

  test(
    'stale payment and overpayment roll back without changing balances',
    () async {
      final db = await DatabaseHelper().database;
      final originalTransaction = (await db.query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      )).single;
      final obligation = (await splits.getSplitById(
        splitId,
      ))!.obligations!.singleWhere((o) => o.fromParticipantId == null);
      await splits.recordObligationPayment(
        obligation.id!,
        2500,
        expectedRemainingPaise: 10000,
      );
      await expectLater(
        splits.recordObligationPayment(
          obligation.id!,
          2500,
          expectedRemainingPaise: 10000,
        ),
        throwsStateError,
      );
      await expectLater(
        splits.recordObligationPayment(
          obligation.id!,
          8000,
          expectedRemainingPaise: 7500,
        ),
        throwsArgumentError,
      );
      final after = (await splits.getSplitById(
        splitId,
      ))!.obligations!.singleWhere((o) => o.id == obligation.id);
      expect(after.paidPaise, 2500);
      expect(after.remainingPaise, 7500);
      final updatedTransaction = (await db.query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      )).single;
      expect(updatedTransaction['id'], originalTransaction['id']);
      expect(updatedTransaction['amount'], 75);
    },
  );

  test(
    'individual, contact, and group payments update one shared obligation ledger',
    () async {
      final initial = (await splits.getSplitById(splitId))!;
      final userToAadarsh = initial.obligations!.singleWhere(
        (obligation) => obligation.fromParticipantId == null,
      );

      await splits.recordObligationPayment(
        userToAadarsh.id!,
        3000,
        expectedRemainingPaise: 10000,
      );
      var afterIndividualPartial = (await splits.getSplitById(splitId))!;
      expect(
        afterIndividualPartial.obligations!
            .singleWhere((obligation) => obligation.id == userToAadarsh.id)
            .remainingPaise,
        7000,
      );

      final contactPreview = await transactions.getContactSettlementPreview(
        aadarshId,
      );
      final contactComponent = contactPreview.components.singleWhere(
        (component) => component.obligationId == userToAadarsh.id,
      );
      await transactions.settleContactBalance(
        contactId: aadarshId,
        settleFull: false,
        amount: 20,
        paymentDescription: 'Paid from contact screen',
        offsetDescription: 'Offset',
        expectedPreviewToken: contactPreview.token,
        directAllocationPaise: 0,
        obligationAllocationsPaise: {contactComponent.obligationId: 2000},
      );
      final afterContactPartial = (await splits.getSplitById(splitId))!;
      expect(
        afterContactPartial.obligations!
            .singleWhere((obligation) => obligation.id == userToAadarsh.id)
            .remainingPaise,
        5000,
      );

      await splits.recordObligationPayment(
        userToAadarsh.id!,
        5000,
        expectedRemainingPaise: 5000,
      );
      afterIndividualPartial = (await splits.getSplitById(splitId))!;
      final outstandingSnapshot = {
        for (final obligation in afterIndividualPartial.obligations!)
          if (obligation.remainingPaise > 0)
            obligation.id!: obligation.remainingPaise,
      };
      await splits.settleSplit(
        splitId,
        expectedRemainingPaiseByObligation: outstandingSnapshot,
      );

      final settled = (await splits.getSplitById(splitId))!;
      expect(settled.status, AppConstants.statusSettled);
      expect(
        settled.obligations!.fold<int>(
          0,
          (sum, obligation) => sum + obligation.remainingPaise,
        ),
        0,
      );
      expect(
        settled.obligations!.fold<int>(
          0,
          (sum, obligation) => sum + obligation.paidPaise,
        ),
        30000,
      );
      expect(
        (await splits.getObligationPaymentEvents(
          userToAadarsh.id!,
        )).map((event) => event.amountPaise).toList(),
        [3000, 2000, 5000],
      );
      expect(
        (await transactions.getContactActivityStats(aadarshId))['net_balance'],
        0,
      );
    },
  );

  test(
    'stale group confirmation rolls back and requires a fresh snapshot',
    () async {
      final before = (await splits.getSplitById(splitId))!;
      final staleSnapshot = {
        for (final obligation in before.obligations!)
          if (obligation.remainingPaise > 0)
            obligation.id!: obligation.remainingPaise,
      };
      final selected = before.obligations!.first;
      await splits.recordObligationPayment(
        selected.id!,
        1000,
        expectedRemainingPaise: selected.remainingPaise,
      );

      await expectLater(
        splits.settleSplit(
          splitId,
          expectedRemainingPaiseByObligation: staleSnapshot,
        ),
        throwsStateError,
      );
      var afterStaleAttempt = (await splits.getSplitById(splitId))!;
      expect(
        afterStaleAttempt.obligations!.fold<int>(
          0,
          (sum, obligation) => sum + obligation.paidPaise,
        ),
        1000,
      );
      expect(
        afterStaleAttempt.obligations!.every(
          (obligation) => obligation.remainingPaise > 0,
        ),
        isTrue,
      );

      final freshSnapshot = {
        for (final obligation in afterStaleAttempt.obligations!)
          if (obligation.remainingPaise > 0)
            obligation.id!: obligation.remainingPaise,
      };
      await splits.settleSplit(
        splitId,
        expectedRemainingPaiseByObligation: freshSnapshot,
      );
      afterStaleAttempt = (await splits.getSplitById(splitId))!;
      expect(afterStaleAttempt.status, AppConstants.statusSettled);
      expect(
        afterStaleAttempt.obligations!.fold<int>(
          0,
          (sum, obligation) => sum + obligation.paidPaise,
        ),
        30000,
      );
    },
  );

  test(
    'generated contact balance cannot be edited outside its obligation',
    () async {
      final db = await DatabaseHelper().database;
      final generated = (await db.query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      )).single;
      final id = generated['id'] as int;
      await expectLater(transactions.deleteTransaction(id), throwsStateError);
      await expectLater(
        transactions.updateTransaction(
          TransactionModel.fromMap(generated).copyWith(amount: 1),
        ),
        throwsStateError,
      );
      expect(
        (await db.query(
          'transactions',
          where: 'id = ?',
          whereArgs: [id],
        )).single['amount'],
        100.0,
      );
    },
  );

  test('mismatched generated balance blocks contact settlement', () async {
    final db = await DatabaseHelper().database;
    await db.update(
      'transactions',
      {'amount': 99.0},
      where: 'source_type = ? AND source_id = ?',
      whereArgs: [AppConstants.sourceTypeSplit, splitId],
    );
    await expectLater(
      transactions.getContactSettlementPreview(aadarshId),
      throwsStateError,
    );
    expect(
      (await splits.getSplitById(
        splitId,
      ))!.obligations!.where((obligation) => obligation.paidPaise > 0),
      isEmpty,
    );
  });

  test('contact payments reject fractions smaller than one paisa', () async {
    await expectLater(
      transactions.settleContactBalance(
        contactId: aadarshId,
        settleFull: false,
        amount: 0.015,
        paymentDescription: 'Cash payment',
        offsetDescription: 'Offset',
      ),
      throwsArgumentError,
    );
    final obligations = (await splits.getSplitById(splitId))!.obligations!;
    expect(obligations.any((obligation) => obligation.paidPaise != 0), false);
  });

  test(
    'a recorded payment locks amounts while allowing a title correction',
    () async {
      final initial = (await splits.getSplitById(splitId))!;
      final obligation = initial.obligations!.singleWhere(
        (item) => item.fromParticipantId == null,
      );
      await splits.recordObligationPayment(obligation.id!, 1000);
      final paid = (await splits.getSplitById(splitId))!;
      final changedPeople = paid.participants!
          .map(
            (person) => person.contactId == shoyebId
                ? person.copyWith(shareAmount: person.shareAmount + 1)
                : person,
          )
          .toList();
      await expectLater(
        splits.updateSplitWithParticipants(paid, changedPeople, paid.bills),
        throwsStateError,
      );
      await splits.updateSplitWithParticipants(
        paid.copyWith(title: 'Lunch corrected'),
        paid.participants!,
        paid.bills!
            .map((bill) => bill.copyWith(title: 'Lunch receipt corrected'))
            .toList(),
      );
      final after = (await splits.getSplitById(splitId))!;
      expect(after.title, 'Lunch corrected');
      expect(after.bills!.single.title, 'Lunch receipt corrected');
      expect(
        after.obligations!
            .singleWhere((item) => item.id == obligation.id)
            .paidPaise,
        1000,
      );
    },
  );

  test(
    'partial contact allocation uses the selected edge and rejects stale preview',
    () async {
      final preview = await transactions.getContactSettlementPreview(aadarshId);
      final component = preview.components.single;
      await transactions.settleContactBalance(
        contactId: aadarshId,
        settleFull: false,
        amount: 30,
        paymentDescription: 'Cash payment',
        offsetDescription: 'Offset',
        expectedPreviewToken: preview.token,
        directAllocationPaise: 0,
        obligationAllocationsPaise: {component.obligationId: 3000},
      );
      await expectLater(
        transactions.settleContactBalance(
          contactId: aadarshId,
          settleFull: false,
          amount: 30,
          paymentDescription: 'Cash payment',
          offsetDescription: 'Offset',
          expectedPreviewToken: preview.token,
          directAllocationPaise: 0,
          obligationAllocationsPaise: {component.obligationId: 3000},
        ),
        throwsStateError,
      );
      final after = (await splits.getSplitById(
        splitId,
      ))!.obligations!.singleWhere((o) => o.id == component.obligationId);
      expect(after.paidPaise, 3000);
      expect(after.remainingPaise, 7000);
    },
  );

  test(
    'group detail payment has a real settled contact history entry',
    () async {
      final obligation = (await splits.getSplitById(
        splitId,
      ))!.obligations!.singleWhere((o) => o.fromParticipantId == null);
      await splits.recordObligationPayment(
        obligation.id!,
        5000,
        expectedRemainingPaise: 10000,
      );
      final history = await transactions.getContactActivity(aadarshId);
      expect(
        history.any(
          (item) =>
              item.isSettlement &&
              item.description == 'Group payment: Lunch' &&
              item.amount == 50,
        ),
        isTrue,
      );
      expect(
        history.any(
          (item) =>
              !item.isSettlement &&
              item.description == 'Split: Lunch' &&
              item.amount == 50,
        ),
        isTrue,
      );
      expect(
        (await transactions.getContactActivityStats(aadarshId))['net_balance'],
        -50,
      );
      final ledger = await transactions.getLedgerActivity(
        category: AppConstants.categorySplit,
      );
      expect(
        ledger.any(
          (item) =>
              item.isSettlement && item.description == 'Group payment: Lunch',
        ),
        isTrue,
      );
      expect(
        ledger.any(
          (item) =>
              item.contactId == shoyebId &&
              item.description == 'Split history: Lunch' &&
              !item.isSettlement,
        ),
        isTrue,
      );
    },
  );

  test(
    'reversal restores only its edge and keeps the original event',
    () async {
      final obligation = (await splits.getSplitById(
        splitId,
      ))!.obligations!.singleWhere((o) => o.fromParticipantId == null);
      await splits.recordObligationPayment(
        obligation.id!,
        5000,
        expectedRemainingPaise: 10000,
      );
      final original = (await splits.getObligationPaymentEvents(
        obligation.id!,
      )).single;
      await splits.reverseGroupPaymentEvent(
        original.id!,
        'Payment was entered twice',
      );
      final events = await splits.getObligationPaymentEvents(obligation.id!);
      expect(events.length, 2);
      expect(events.last.reversesEventId, original.id);
      expect(events.last.amountPaise, -5000);
      final after = (await splits.getSplitById(
        splitId,
      ))!.obligations!.singleWhere((o) => o.id == obligation.id);
      expect(after.remainingPaise, 10000);
      expect(
        (await transactions.getContactActivity(
          aadarshId,
        )).where((item) => item.isSettlement),
        isEmpty,
      );
      await expectLater(
        splits.reverseGroupPaymentEvent(original.id!, 'Again'),
        throwsA(isA<Exception>()),
      );
    },
  );

  test('opposite group obligations offset without a cash transfer', () async {
    final secondId = await splits.createSplitWithParticipants(
      SplitExpenseModel(
        title: 'Shared taxi',
        totalAmount: 200,
        paidByUser: 200,
        date: DateTime(2026, 11, 5),
        status: AppConstants.statusPending,
      ),
      [
        SplitParticipantModel(
          splitId: 0,
          contactId: aadarshId,
          shareAmount: 100,
          status: AppConstants.statusPending,
        ),
      ],
    );
    final preview = await transactions.getContactSettlementPreview(aadarshId);
    expect(preview.splitNetPaise, 0);
    expect(preview.components.length, 2);
    final result = await transactions.settleContactBalance(
      contactId: aadarshId,
      settleFull: true,
      amount: 0,
      paymentDescription: 'Cash payment',
      offsetDescription: 'Offset',
      expectedPreviewToken: preview.token,
    );
    expect(result.cashAmount, 0);
    expect(result.offsetAmount, 100);
    expect(result.splitSettled, 200);
    expect(
      (await transactions.getContactSettlementPreview(aadarshId)).components,
      isEmpty,
    );
    expect(
      (await splits.getSplitById(secondId))!.status,
      AppConstants.statusSettled,
    );
    expect(
      (await splits.getSplitById(splitId))!.status,
      AppConstants.statusPending,
    );
  });

  test('direct balance offsets the exact user to contact group edge', () async {
    final db = await DatabaseHelper().database;
    final date = DateTime(2026, 11, 5).toIso8601String();
    await db.insert('transactions', {
      'type': AppConstants.typeLend,
      'transaction_category': AppConstants.categoryCash,
      'contact_id': aadarshId,
      'amount': 100.0,
      'date': date,
      'created_at': date,
      'updated_at': date,
    });
    final result = await transactions.settleContactBalance(
      contactId: aadarshId,
      settleFull: true,
      amount: 0,
      paymentDescription: 'Cash payment',
      offsetDescription: 'Offset',
    );
    expect(result.cashAmount, 0);
    expect(result.offsetAmount, 100);
    expect(result.directSettled, 100);
    expect(result.splitSettled, 100);
    final obligations = (await splits.getSplitById(splitId))!.obligations!;
    expect(
      obligations.singleWhere((o) => o.fromParticipantId == null).paidPaise,
      10000,
    );
    expect(obligations.where((o) => o.remainingPaise == 10000).length, 2);
  });

  test('UPI full settlement rejects a stale paid amount', () async {
    await expectLater(
      transactions.settleContactBalance(
        contactId: aadarshId,
        settleFull: true,
        amount: 90,
        paymentDescription: 'UPI payment',
        offsetDescription: 'Offset',
        settlementMethod: AppConstants.settlementMethodUpi,
      ),
      throwsStateError,
    );
    final obligation = (await splits.getSplitById(
      splitId,
    ))!.obligations!.singleWhere((o) => o.fromParticipantId == null);
    expect(obligation.paidPaise, 0);
  });

  Future<void> reopenAsVersion17() async {
    final path = '${directory.path}/ledger.db';
    await DatabaseHelper().closeForTesting();
    final old = await databaseFactoryFfi.openDatabase(path);
    await old.execute('DROP TABLE split_payment_events');
    await old.execute('DROP TABLE split_obligations');
    await old.execute(
      'ALTER TABLE contact_settlement_effects DROP COLUMN split_obligation_id',
    );
    await old.execute('ALTER TABLE split_expenses DROP COLUMN settlement_mode');
    await old.execute('PRAGMA user_version = 17');
    await old.close();
    await DatabaseHelper().openForTesting(path);
  }

  test(
    'version 17 upgrade converts only balance-equivalent unpaid splits',
    () async {
      final beforeTransactions = await (await DatabaseHelper().database).query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      );
      await reopenAsVersion17();
      final split = (await splits.getSplitById(splitId))!;
      expect(split.settlementMode, SplitExpenseModel.edgeLedgerSettlement);
      expect(split.obligations!.length, 3);
      final afterTransactions = await (await DatabaseHelper().database).query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      );
      expect(
        afterTransactions.map((r) => r['id']).toList(),
        beforeTransactions.map((r) => r['id']).toList(),
      );
    },
  );

  test('version 17 upgrade preserves ambiguous payments for review', () async {
    final db = await DatabaseHelper().database;
    final aadarsh = (await splits.getParticipantsBySplitId(
      splitId,
    )).singleWhere((p) => p.contactId == aadarshId);
    await db.update(
      'split_participants',
      {'paid': 100.0},
      where: 'id = ?',
      whereArgs: [aadarsh.id],
    );
    await reopenAsVersion17();
    final split = (await splits.getSplitById(splitId))!;
    expect(split.settlementMode, SplitExpenseModel.reviewRequiredSettlement);
    expect(split.obligations, isEmpty);
    expect(
      split.participants!.singleWhere((p) => p.contactId == aadarshId).paid,
      100,
    );
    await splits.updateSplitWithParticipants(
      split.copyWith(title: 'Lunch note corrected'),
      split.participants!,
      split.bills,
    );
    expect((await splits.getSplitById(splitId))!.title, 'Lunch note corrected');
    await expectLater(
      splits.updateSplitWithParticipants(
        split.copyWith(settlementMode: SplitExpenseModel.edgeLedgerSettlement),
        split.participants!,
        split.bills,
      ),
      throwsStateError,
    );
    await expectLater(splits.settleSplit(splitId), throwsStateError);
    final history = await transactions.getContactActivity(aadarshId);
    expect(history.single.description, 'Split history: Lunch note corrected');
    expect(history.single.isSettlement, false);
    expect(
      (await transactions.getContactActivityStats(
        aadarshId,
      ))['unverified_split_net_balance'],
      -100,
    );
    final dashboard = await transactions.getDashboardSummary();
    expect(dashboard['total_payable'], 0);
    final contactWise = await transactions.getContactWiseSummary();
    final aadarshSummary = contactWise.singleWhere(
      (row) => row['contact_id'] == aadarshId,
    );
    expect((aadarshSummary['total_borrowed'] as num).toDouble(), 0);
    expect((aadarshSummary['unverified_split_net'] as num).toDouble(), -100);
    expect(aadarshSummary['unverified_split_count'], 1);
    expect(
      await transactions.getContactSummaryCount(balanceFilter: 'pending'),
      3,
    );
    expect(
      await transactions.getContactSummaryCount(balanceFilter: 'settled'),
      0,
    );
    expect(
      (await transactions.getContactWiseSummary(
        balanceFilter: 'pending',
      )).map((row) => row['contact_id']),
      containsAll([shoyebId, angatId, aadarshId]),
    );
  });

  test(
    'guided review assigns old contact payment to You without clearing peers',
    () async {
      final db = await DatabaseHelper().database;
      final aadarsh = (await splits.getParticipantsBySplitId(
        splitId,
      )).singleWhere((p) => p.contactId == aadarshId);
      final date = DateTime(2026, 11, 5).toIso8601String();
      final settlementId = await db.insert('contact_settlements', {
        'contact_id': aadarshId,
        'net_amount': 100.0,
        'direction': AppConstants.typeBorrow,
        'split_cleared': 100.0,
        'date': date,
        'created_at': date,
        'updated_at': date,
      });
      final effectId = await db.insert('contact_settlement_effects', {
        'settlement_id': settlementId,
        'effect_type': 'split_participant',
        'amount': 100.0,
        'direction': AppConstants.typeBorrow,
        'split_id': splitId,
        'split_participant_id': aadarsh.id,
        'created_at': date,
      });
      await db.update(
        'split_participants',
        {'paid': 100.0},
        where: 'id = ?',
        whereArgs: [aadarsh.id],
      );
      await reopenAsVersion17();
      final review = (await splits.getSplitById(splitId))!;
      final routes = SplitObligationCalculator.build(
        review,
        review.participants!,
      );
      final userRoute = routes.singleWhere(
        (r) => r.fromParticipantId == null && r.toParticipantId == aadarsh.id,
      );
      final linked = await splits.getReviewEffects(splitId);
      expect(linked.single.id, effectId);
      await expectLater(
        splits.completeSettlementReview(
          splitId,
          effectRouteOrders: {effectId: userRoute.routeOrder},
          manualPaidByRouteOrder: const {},
          note: 'Verified bank transfer',
          acknowledgeBalanceCorrection: false,
        ),
        throwsStateError,
      );
      expect(
        (await splits.getSplitById(splitId))!.settlementMode,
        SplitExpenseModel.reviewRequiredSettlement,
      );
      await splits.completeSettlementReview(
        splitId,
        effectRouteOrders: {effectId: userRoute.routeOrder},
        manualPaidByRouteOrder: const {},
        note: 'Verified bank transfer',
        acknowledgeBalanceCorrection: true,
      );
      final converted = (await splits.getSplitById(splitId))!;
      expect(converted.settlementMode, SplitExpenseModel.edgeLedgerSettlement);
      expect(
        converted.obligations!
            .singleWhere((o) => o.fromParticipantId == null)
            .remainingPaise,
        0,
      );
      expect(
        converted.obligations!.where((o) => o.remainingPaise == 10000).length,
        2,
      );
      expect(
        converted.participants!.singleWhere((p) => p.contactId == aadarshId).id,
        aadarsh.id,
      );
      final effect = (await (await DatabaseHelper().database).query(
        'contact_settlement_effects',
        where: 'id = ?',
        whereArgs: [effectId],
      )).single;
      expect(effect['split_obligation_id'], isNotNull);
      final effectEvent = (await splits.getObligationPaymentEvents(
        effect['split_obligation_id'] as int,
      )).single;
      await expectLater(
        splits.reverseGroupPaymentEvent(effectEvent.id!, 'Incorrect payment'),
        throwsStateError,
      );
      expect(
        (await splits.getObligationPaymentEvents(
          effect['split_obligation_id'] as int,
        )).length,
        1,
      );
      final audits = await (await DatabaseHelper().database).query(
        'split_review_audit',
        where: 'split_id = ?',
        whereArgs: [splitId],
      );
      expect(audits.length, 1);
      expect(
        (await transactions.getContactActivityStats(aadarshId))['net_balance'],
        0,
      );
    },
  );

  test(
    'review audit locks amounts even when no new payment was assigned',
    () async {
      final db = await DatabaseHelper().database;
      final participant = (await splits.getParticipantsBySplitId(
        splitId,
      )).singleWhere((person) => person.contactId == aadarshId);
      await db.update(
        'split_participants',
        {'paid': 10.0},
        where: 'id = ?',
        whereArgs: [participant.id],
      );
      await reopenAsVersion17();
      await splits.completeSettlementReview(
        splitId,
        effectRouteOrders: const {},
        manualPaidByRouteOrder: const {},
        note: 'Old paid marker could not be verified',
        acknowledgeBalanceCorrection: true,
      );
      final reviewed = (await splits.getSplitById(splitId))!;
      expect(
        reviewed.obligations!.every((route) => route.paidPaise == 0),
        true,
      );
      final changed = reviewed.participants!
          .map(
            (person) => person.contactId == shoyebId
                ? person.copyWith(shareAmount: person.shareAmount + 1)
                : person,
          )
          .toList();
      await expectLater(
        splits.updateSplitWithParticipants(reviewed, changed, reviewed.bills),
        throwsStateError,
      );
    },
  );

  test('deletion and clearing protect then remove recorded payments', () async {
    final obligation = (await splits.getSplitById(
      splitId,
    ))!.obligations!.singleWhere((o) => o.fromParticipantId == null);
    await splits.recordObligationPayment(
      obligation.id!,
      100,
      expectedRemainingPaise: obligation.remainingPaise,
    );
    await expectLater(splits.deleteSplit(splitId), throwsStateError);
    await expectLater(
      ContactRepository().deleteContact(aadarshId),
      throwsStateError,
    );
    await DatabaseHelper().clearAllData();
    final db = await DatabaseHelper().database;
    for (final table in [
      'split_payment_events',
      'split_obligations',
      'contact_settlement_effects',
      'contact_settlements',
    ]) {
      final rows = await db.rawQuery('SELECT COUNT(*) AS count FROM $table');
      expect(rows.single['count'], 0, reason: table);
    }
  });

  test(
    'new settlement and contact records survive a JSON table round trip',
    () async {
      await transactions.settleContactBalance(
        contactId: aadarshId,
        settleFull: false,
        amount: 25,
        paymentDescription: 'Cash payment',
        offsetDescription: 'Offset',
      );
      final db = await DatabaseHelper().database;
      const order = [
        'contacts',
        'transactions',
        'split_expenses',
        'split_review_audit',
        'split_participants',
        'split_bills',
        'split_bill_shares',
        'split_obligations',
        'split_payment_events',
        'contact_settlements',
        'contact_settlement_effects',
      ];
      final export = <String, List<Map<String, Object?>>>{};
      for (final table in order) {
        export[table] = await db.query(table);
      }
      final restored = SettingsDrawer.parseBackupRowsForTesting(
        jsonEncode({'backup_format': 3, 'data': export}),
      );
      await db.transaction((txn) async {
        for (final table in order.reversed) {
          await txn.delete(table);
        }
        for (final table in order) {
          for (final row in restored[table] as List<dynamic>) {
            await txn.insert(table, Map<String, Object?>.from(row as Map));
          }
        }
      });
      final split = (await splits.getSplitById(splitId))!;
      expect(
        split.obligations!
            .singleWhere((o) => o.fromParticipantId == null)
            .paidPaise,
        2500,
      );
      final effects = await db.query('contact_settlement_effects');
      expect(effects.length, 1);
      expect(effects.single['split_obligation_id'], isNotNull);
      expect(
        (await transactions.getContactActivityStats(aadarshId))['net_balance'],
        -75,
      );
    },
  );
}

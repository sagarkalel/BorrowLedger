import 'dart:io';

import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/data/database/database_helper.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late SplitRepository repository;
  late int contactId;
  final date = DateTime(2026, 12, 1);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('receipt_repository_');
    await DatabaseHelper().openForTesting('${directory.path}/ledger.db');
    final db = await DatabaseHelper().database;
    contactId = await db.insert('contacts', {
      'name': 'Friend',
      'created_at': date.toIso8601String(),
      'updated_at': date.toIso8601String(),
    });
    repository = SplitRepository();
  });

  tearDown(() async {
    await DatabaseHelper().closeForTesting();
    await directory.delete(recursive: true);
  });

  SplitBillModel food(int amountPaise) => SplitBillModel(
    splitId: 0,
    title: 'Lunch',
    amount: amountPaise / 100,
    paidByUser: true,
    date: date,
    shares: SplitBillAllocation.equalShares(amountPaise, [null, contactId]),
  );

  SplitBillModel gst(int amountPaise) => SplitBillModel(
    splitId: 0,
    title: 'GST',
    kind: SplitBillModel.gstKind,
    amount: amountPaise / 100,
    paidByUser: true,
    date: date,
    splitEqually: false,
  );

  SplitExpenseModel expense(int discountPaise, {int? id}) => SplitExpenseModel(
    id: id,
    title: 'Lunch',
    totalAmount: 0,
    paidByUser: 0,
    date: date,
    status: AppConstants.statusPending,
    allocationMode: SplitExpenseModel.perBillAllocation,
    discountInput: discountPaise,
  );

  List<SplitParticipantModel> participants() => [
    SplitParticipantModel(
      splitId: 0,
      contactId: contactId,
      shareAmount: 0,
      status: AppConstants.statusPending,
    ),
  ];

  test(
    'save and edit recalculate net amounts, shares, and obligations',
    () async {
      final id = await repository.createSplitWithParticipants(
        expense(1000),
        participants(),
        [food(10000), gst(500)],
      );
      final saved = (await repository.getSplitById(id))!;
      expect(saved.totalAmount, 95);
      expect(saved.paidByUser, 95);
      expect(saved.participants!.single.shareAmount, 47.50);
      expect(saved.bills!.last.kind, SplitBillModel.gstKind);
      expect(saved.bills!.last.shares.map((share) => share.amountPaise), [
        250,
        250,
      ]);
      expect(saved.obligations!.single.amountPaise, 4750);
      expect(await repository.canEditFinancials(id), true);
      final db = await DatabaseHelper().database;
      final rows = <String, List<Map<String, dynamic>>>{
        for (final table in [
          'split_expenses',
          'split_participants',
          'split_bills',
          'split_bill_shares',
        ])
          table: (await db.query(
            table,
          )).map(Map<String, dynamic>.from).toList(),
      };
      SplitBillAllocation.validateBackupRows(rows);
      rows['split_expenses']!.single['discount_amount_paise'] = 999;
      expect(
        () => SplitBillAllocation.validateBackupRows(rows),
        throwsFormatException,
      );

      await repository.updateSplitWithParticipants(
        saved.copyWith(discountInput: 2000),
        saved.participants,
        saved.bills,
      );
      final updated = (await repository.getSplitById(id))!;
      expect(updated.totalAmount, 85);
      expect(updated.participants!.single.shareAmount, 42.50);
      expect(updated.obligations!.single.amountPaise, 4250);
      final generated = await db.query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, id],
      );
      expect(generated.single['amount'], 42.5);
    },
  );

  test(
    'a payment locks financial edits while metadata remains editable',
    () async {
      final id = await repository.createSplitWithParticipants(
        expense(0),
        participants(),
        [food(10000)],
      );
      final before = (await repository.getSplitById(id))!;
      await repository.recordObligationPayment(
        before.obligations!.single.id!,
        100,
      );
      expect(await repository.canEditFinancials(id), false);
      await expectLater(
        repository.updateSplitWithParticipants(
          before.copyWith(discountInput: 1000),
          before.participants,
          before.bills,
        ),
        throwsStateError,
      );
      await repository.updateSplitMetadata(
        id,
        'Lunch corrected',
        'Receipt note',
      );
      final after = (await repository.getSplitById(id))!;
      expect(after.title, 'Lunch corrected');
      expect(after.totalAmount, 100);
      expect(after.obligations!.single.paidPaise, 100);
    },
  );

  test(
    'zero-obligation settled expense remains financially editable',
    () async {
      final ownBill = SplitBillModel(
        splitId: 0,
        title: 'Own food',
        amount: 10,
        paidByUser: true,
        date: date,
        shares: const [SplitBillShareModel(contactId: null, amountPaise: 1000)],
        splitEqually: false,
        everyoneSelection: false,
      );
      final friendBill = SplitBillModel(
        splitId: 0,
        title: 'Friend food',
        amount: 10,
        paidByUser: false,
        paidByContactId: contactId,
        date: date,
        shares: [SplitBillShareModel(contactId: contactId, amountPaise: 1000)],
        splitEqually: false,
        everyoneSelection: false,
      );
      final id = await repository.createSplitWithParticipants(
        expense(0),
        participants(),
        [ownBill, friendBill],
      );
      final saved = (await repository.getSplitById(id))!;
      expect(saved.status, AppConstants.statusSettled);
      expect(saved.obligations, isEmpty);
      expect(await repository.canEditFinancials(id), true);
      await repository.updateSplitWithParticipants(saved, saved.participants, [
        saved.bills!.first.copyWith(
          amount: 20,
          shares: const [
            SplitBillShareModel(contactId: null, amountPaise: 2000),
          ],
        ),
        saved.bills!.last,
      ]);
      expect((await repository.getSplitById(id))!.totalAmount, 30);
    },
  );

  test('version 18 expense upgrades with zero adjustments', () async {
    final id = await repository.createSplitWithParticipants(
      expense(0),
      participants(),
      [food(10000)],
    );
    await DatabaseHelper().closeForTesting();
    final path = '${directory.path}/ledger.db';
    final oldDb = await sqflite.openDatabase(path);
    for (final column in [
      'discount_mode',
      'discount_input',
      'discount_amount_paise',
      'checkout_payer_contact_id',
      'checkout_payer_chosen',
    ]) {
      await oldDb.execute('ALTER TABLE split_expenses DROP COLUMN $column');
    }
    await oldDb.execute('ALTER TABLE split_bills DROP COLUMN kind');
    await oldDb.execute('PRAGMA user_version = 18');
    await oldDb.close();
    await DatabaseHelper().openForTesting(path);
    final restored = (await repository.getSplitById(id))!;
    expect(restored.totalAmount, 100);
    expect(restored.discountInput, 0);
    expect(restored.discountAmountPaise, 0);
    expect(restored.bills!.single.kind, SplitBillModel.itemKind);
    expect(restored.participants!.single.shareAmount, 50);
  });
}

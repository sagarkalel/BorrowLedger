import 'dart:io';

import 'package:borrow_ledger/data/database/database_helper.dart';
import 'package:borrow_ledger/data/repositories/contact_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('contact_review_');
    await DatabaseHelper().openForTesting('${directory.path}/ledger.db');
  });
  tearDown(() async {
    await DatabaseHelper().closeForTesting();
    await directory.delete(recursive: true);
  });

  test(
    'contact list and search separate review balance from actionable balance',
    () async {
      final db = await DatabaseHelper().database;
      const date = '2026-11-06T10:00:00.000';
      final contactId = await db.insert('contacts', {
        'name': 'Aadarsh',
        'created_at': date,
        'updated_at': date,
      });
      final splitId = await db.insert('split_expenses', {
        'title': 'Old lunch',
        'total_amount': 200.0,
        'paid_by_user': 0.0,
        'date': date,
        'status': 'pending',
        'settlement_mode': 'review_required',
        'created_at': date,
        'updated_at': date,
      });
      await db.insert('split_participants', {
        'split_id': splitId,
        'contact_id': contactId,
        'share_amount': 100.0,
        'expense_paid': 200.0,
      });
      await db.insert('transactions', {
        'type': 'borrow',
        'transaction_category': 'split',
        'contact_id': contactId,
        'amount': 100.0,
        'source_type': 'split',
        'source_id': splitId,
        'date': date,
        'created_at': date,
        'updated_at': date,
      });
      await db.insert('transactions', {
        'type': 'lend',
        'transaction_category': 'cash',
        'contact_id': contactId,
        'amount': 25.0,
        'date': date,
        'created_at': date,
        'updated_at': date,
      });
      final repository = ContactRepository();
      final byId = (await repository.getContactById(contactId))!;
      expect(byId.netBalance, 25);
      expect(byId.unverifiedSplitNet, -100);
      expect(byId.unverifiedSplitCount, 1);
      expect(byId.transactionCount, 2);
      final listed = (await repository.getAllContacts()).single;
      final searched = (await repository.searchContacts('Aadarsh')).single;
      expect(listed.netBalance, byId.netBalance);
      expect(searched.unverifiedSplitNet, byId.unverifiedSplitNet);
      expect(searched.unverifiedSplitCount, 1);
    },
  );

  test('opposing unverified entries still require review', () async {
    final db = await DatabaseHelper().database;
    const date = '2026-11-06T10:00:00.000';
    final contactId = await db.insert('contacts', {
      'name': 'Shoyeb',
      'created_at': date,
      'updated_at': date,
    });
    final splitId = await db.insert('split_expenses', {
      'title': 'Old group',
      'total_amount': 200.0,
      'paid_by_user': 0.0,
      'date': date,
      'status': 'pending',
      'settlement_mode': 'review_required',
      'created_at': date,
      'updated_at': date,
    });
    await db.insert('split_participants', {
      'split_id': splitId,
      'contact_id': contactId,
      'share_amount': 100.0,
      'expense_paid': 100.0,
    });
    for (final type in ['borrow', 'lend']) {
      await db.insert('transactions', {
        'type': type,
        'transaction_category': 'split',
        'contact_id': contactId,
        'amount': 100.0,
        'source_type': 'split',
        'source_id': splitId,
        'date': date,
        'created_at': date,
        'updated_at': date,
      });
    }
    final summary = (await ContactRepository().getContactById(contactId))!;
    expect(summary.netBalance, 0);
    expect(summary.unverifiedSplitNet, 0);
    expect(summary.unverifiedSplitCount, 1);
  });

  test('peer-only participation remains marked for review', () async {
    final db = await DatabaseHelper().database;
    const date = '2026-11-06T10:00:00.000';
    final contactId = await db.insert('contacts', {
      'name': 'Angat',
      'created_at': date,
      'updated_at': date,
    });
    final splitId = await db.insert('split_expenses', {
      'title': 'Old lunch',
      'total_amount': 200.0,
      'paid_by_user': 0.0,
      'date': date,
      'status': 'pending',
      'settlement_mode': 'review_required',
      'created_at': date,
      'updated_at': date,
    });
    await db.insert('split_participants', {
      'split_id': splitId,
      'contact_id': contactId,
      'share_amount': 100.0,
      'expense_paid': 0.0,
    });
    final summary = (await ContactRepository().getContactById(contactId))!;
    expect(summary.netBalance, 0);
    expect(summary.unverifiedSplitNet, 0);
    expect(summary.unverifiedSplitCount, 1);
  });
}

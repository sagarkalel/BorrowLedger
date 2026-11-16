import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_obligation_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

class SplitSettlementStore {
  static Future<List<SplitObligationModel>> getObligations(
    sqflite.DatabaseExecutor db,
    int splitId,
  ) async {
    final rows = await db.rawQuery(
      '''
      SELECT o.*,
        COALESCE((SELECT SUM(e.amount_paise) FROM split_payment_events e
                  WHERE e.obligation_id = o.id), 0) AS paid_paise,
        cf.name AS from_name, ct.name AS to_name
      FROM split_obligations o
      LEFT JOIN split_participants pf ON pf.id = o.from_participant_id
      LEFT JOIN contacts cf ON cf.id = pf.contact_id
      LEFT JOIN split_participants pt ON pt.id = o.to_participant_id
      LEFT JOIN contacts ct ON ct.id = pt.contact_id
      WHERE o.split_id = ?
      ORDER BY o.route_order ASC, o.id ASC
      ''',
      [splitId],
    );
    return rows.map(SplitObligationModel.fromMap).toList();
  }

  static Future<void> replaceUnpaidObligations(
    sqflite.Transaction txn,
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
  ) async {
    final splitId = split.id!;
    final events = await txn.rawQuery(
      '''SELECT e.id FROM split_payment_events e
         JOIN split_obligations o ON o.id = e.obligation_id
         WHERE o.split_id = ? LIMIT 1''',
      [splitId],
    );
    if (events.isNotEmpty) {
      throw StateError('Financial edits are unavailable after payment.');
    }
    final obligations = SplitObligationCalculator.build(split, participants);
    await txn.delete(
      'split_obligations',
      where: 'split_id = ?',
      whereArgs: [splitId],
    );
    for (final obligation in obligations) {
      await txn.insert('split_obligations', obligation.toMap());
    }
  }

  static Future<int> recordPayment(
    sqflite.Transaction txn, {
    required int obligationId,
    required int amountPaise,
    required String sourceType,
    int? sourceId,
    DateTime? date,
    int? expectedRemainingPaise,
  }) async {
    if (amountPaise <= 0) throw ArgumentError('Payment must be positive.');
    final rows = await txn.rawQuery(
      '''
      SELECT o.split_id, o.amount_paise,
        COALESCE(SUM(e.amount_paise), 0) AS paid_paise,
        se.settlement_mode
      FROM split_obligations o
      JOIN split_expenses se ON se.id = o.split_id
      LEFT JOIN split_payment_events e ON e.obligation_id = o.id
      WHERE o.id = ?
      GROUP BY o.id
      ''',
      [obligationId],
    );
    if (rows.isEmpty) throw StateError('Obligation no longer exists.');
    final row = rows.single;
    if (row['settlement_mode'] != SplitExpenseModel.edgeLedgerSettlement) {
      throw StateError('This expense needs settlement review.');
    }
    final remaining =
        (row['amount_paise'] as num).toInt() -
        (row['paid_paise'] as num).toInt();
    if (expectedRemainingPaise != null && remaining != expectedRemainingPaise) {
      throw StateError('The payment changed. Review the remaining amount.');
    }
    if (amountPaise > remaining) {
      throw ArgumentError('Payment exceeds the remaining obligation.');
    }
    final eventId = await txn.insert('split_payment_events', {
      'obligation_id': obligationId,
      'amount_paise': amountPaise,
      'source_type': sourceType,
      'source_id': sourceId,
      'reverses_event_id': null,
      'date': (date ?? DateTime.now()).toIso8601String(),
    });
    await refreshStatus(txn, (row['split_id'] as num).toInt());
    return eventId;
  }

  static Future<int> reversePayment(
    sqflite.Transaction txn, {
    required int eventId,
    required String reason,
    DateTime? date,
  }) async {
    if (reason.trim().isEmpty) throw ArgumentError('A reason is required.');
    final rows = await txn.rawQuery(
      '''SELECT e.*, o.split_id FROM split_payment_events e
         JOIN split_obligations o ON o.id = e.obligation_id
         WHERE e.id = ?''',
      [eventId],
    );
    if (rows.isEmpty || (rows.single['amount_paise'] as num).toInt() <= 0) {
      throw StateError('Payment cannot be reversed.');
    }
    final row = rows.single;
    final reversalId = await txn.insert('split_payment_events', {
      'obligation_id': row['obligation_id'],
      'amount_paise': -(row['amount_paise'] as num).toInt(),
      'source_type': 'reversal:$reason',
      'source_id': row['id'],
      'reverses_event_id': row['id'],
      'date': (date ?? DateTime.now()).toIso8601String(),
    });
    await refreshStatus(txn, (row['split_id'] as num).toInt());
    return reversalId;
  }

  static Future<void> refreshStatus(
    sqflite.Transaction txn,
    int splitId,
  ) async {
    final obligations = await getObligations(txn, splitId);
    for (final obligation in obligations) {
      if (obligation.paidPaise < 0 ||
          obligation.paidPaise > obligation.amountPaise) {
        throw StateError('Settlement ledger is inconsistent.');
      }
    }
    final isSettled = obligations.every((item) => item.remainingPaise == 0);
    await txn.update(
      'split_expenses',
      {
        'status': isSettled
            ? AppConstants.statusSettled
            : AppConstants.statusPending,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [splitId],
    );
  }
}

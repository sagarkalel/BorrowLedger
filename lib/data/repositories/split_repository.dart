import 'dart:convert';

import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_allocation.dart';
import 'package:borrow_ledger/core/utils/split_obligation_calculator.dart';
import 'package:borrow_ledger/core/utils/split_settlement_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/repositories/split_transaction_sync_helper.dart';
import 'package:borrow_ledger/data/repositories/split_settlement_store.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../database/database_helper.dart';

class SplitReviewEffect {
  final int id;
  final int contactId;
  final String contactName;
  final int amountPaise;
  final String direction;
  final DateTime date;

  const SplitReviewEffect({
    required this.id,
    required this.contactId,
    required this.contactName,
    required this.amountPaise,
    required this.direction,
    required this.date,
  });
}

class SplitRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  Future<void>? _syncAllFuture;
  static const String _activityOrder =
      'updated_at DESC, created_at DESC, id DESC';

  // Helper method to compare doubles with tolerance for floating-point precision
  bool _isAmountFullyPaid(double paid, double shareAmount) {
    const tolerance = 0.01; // 1 cent tolerance
    return (paid - shareAmount).abs() < tolerance || paid >= shareAmount;
  }

  // Create a new split expense
  Future<int> createSplitExpense(SplitExpenseModel split) async {
    if (split.settlementMode != SplitExpenseModel.edgeLedgerSettlement) {
      throw StateError('New group expenses require an edge settlement ledger.');
    }
    if (split.allocationMode == SplitExpenseModel.perBillAllocation) {
      throw StateError(
        'Per-bill expenses require participants and bill shares.',
      );
    }
    _assertLegacyNoAdjustments(split, split.bills);
    return _dbHelper.transaction((txn) async {
      final splitToSave = _splitWithTotalsFromBills(split, split.bills);
      final splitId = await txn.insert('split_expenses', splitToSave.toMap());
      await _replaceBillsInTransaction(
        txn,
        splitId,
        _billsForSplit(
          splitToSave.copyWith(id: splitId),
          const [],
          split.bills,
        ),
      );
      if (splitToSave.settlementMode ==
          SplitExpenseModel.edgeLedgerSettlement) {
        await SplitSettlementStore.replaceUnpaidObligations(
          txn,
          splitToSave.copyWith(id: splitId),
          const [],
        );
      }
      return splitId;
    });
  }

  Future<int> createSplitWithParticipants(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants, [
    List<SplitBillModel>? bills,
  ]) {
    return _dbHelper.transaction((txn) async {
      if (split.settlementMode != SplitExpenseModel.edgeLedgerSettlement) {
        throw StateError(
          'New group expenses require an edge settlement ledger.',
        );
      }
      var explicitBills = bills ?? split.bills;
      if (split.allocationMode != SplitExpenseModel.perBillAllocation) {
        _assertLegacyNoAdjustments(split, explicitBills);
      }
      late SplitExpenseModel splitToSave;
      late List<SplitParticipantModel> participantsToSave;
      if (split.allocationMode == SplitExpenseModel.perBillAllocation) {
        final receipt = SplitReceiptAllocation.calculate(
          split,
          explicitBills ?? [],
          participants,
        );
        splitToSave = receipt.split;
        explicitBills = receipt.bills;
        participantsToSave = receipt.participants;
      } else {
        splitToSave = _splitWithTotalsFromBills(split, explicitBills);
        participantsToSave = explicitBills == null
            ? participants
            : _participantsWithExpensePaidFromBills(
                participants,
                explicitBills,
              );
      }
      final splitId = await txn.insert('split_expenses', splitToSave.toMap());

      for (final participant in participantsToSave) {
        await txn.insert(
          'split_participants',
          participant.copyWith(splitId: splitId).toMap(),
        );
      }

      await _replaceBillsInTransaction(
        txn,
        splitId,
        _billsForSplit(
          splitToSave.copyWith(id: splitId),
          participantsToSave,
          explicitBills,
        ),
      );

      if (splitToSave.settlementMode ==
          SplitExpenseModel.edgeLedgerSettlement) {
        final savedParticipants = await _getParticipantsBySplitIdInTransaction(
          txn,
          splitId,
        );
        await SplitSettlementStore.replaceUnpaidObligations(
          txn,
          splitToSave.copyWith(id: splitId),
          savedParticipants,
        );
      }

      await _syncSplitTransactionsInTransaction(txn, splitId);
      return splitId;
    });
  }

  // Create split participants
  Future<void> createParticipants(
    List<SplitParticipantModel> participants,
  ) async {
    if (participants.isEmpty) return;
    await _dbHelper.transaction((txn) async {
      for (final splitId in participants.map((p) => p.splitId).toSet()) {
        final splitRows = await txn.query(
          'split_expenses',
          columns: ['settlement_mode'],
          where: 'id = ?',
          whereArgs: [splitId],
          limit: 1,
        );
        if (splitRows.isEmpty || splitRows.single['settlement_mode'] != null) {
          throw StateError('Use the full group expense save for participants.');
        }
      }
      for (final participant in participants) {
        await txn.insert('split_participants', participant.toMap());
      }
    });
  }

  Future<void> syncSplitTransactions(int splitId) async {
    await _dbHelper.transaction((txn) async {
      await _syncSplitTransactionsInTransaction(txn, splitId);
    });
  }

  Future<void> _syncSplitTransactionsInTransaction(
    sqflite.Transaction txn,
    int splitId, {
    bool refreshPendingActivity = true,
  }) async {
    await SplitTransactionSyncHelper.syncSplitTransactionsInTransaction(
      txn,
      splitId,
      refreshPendingActivity: refreshPendingActivity,
    );
  }

  Future<void> syncAllSplitTransactions() async {
    final activeSync = _syncAllFuture;
    if (activeSync != null) return activeSync;

    final future = () async {
      final rows = await _dbHelper.rawQuery(
        '''
        SELECT se.id
        FROM split_expenses se
        LEFT JOIN (
          SELECT
            source_id,
            COUNT(*) AS generated_count,
            MAX(updated_at) AS last_generated_update
          FROM transactions
          WHERE source_type = ?
            AND transaction_category = ?
          GROUP BY source_id
        ) gt ON gt.source_id = se.id
        WHERE se.settlement_mode != 'review_required'
          AND ((
            se.status = ?
            AND COALESCE(gt.generated_count, 0) > 0
          ) OR (
            se.status != ?
            AND (
              se.generated_synced_at IS NULL
              OR datetime(se.generated_synced_at) < datetime(se.updated_at)
              OR (
                COALESCE(gt.generated_count, 0) > 0
                AND datetime(gt.last_generated_update) < datetime(se.updated_at)
              )
            )
          ))
        ''',
        [
          AppConstants.sourceTypeSplit,
          AppConstants.categorySplit,
          AppConstants.statusSettled,
          AppConstants.statusSettled,
        ],
      );
      if (rows.isEmpty) return;

      await _dbHelper.transaction((txn) async {
        for (final row in rows) {
          final splitId = row['id'] as int?;
          if (splitId != null) {
            await _syncSplitTransactionsInTransaction(
              txn,
              splitId,
              refreshPendingActivity: false,
            );
          }
        }
      });
    }();

    _syncAllFuture = future.whenComplete(() => _syncAllFuture = null);
    return _syncAllFuture!;
  }

  Future<void> _deleteGeneratedTransactionsInTransaction(
    sqflite.Transaction txn,
    int splitId,
  ) async {
    await SplitTransactionSyncHelper.deleteGeneratedTransactionsInTransaction(
      txn,
      splitId,
    );
  }

  Future<SplitExpenseModel?> _getSplitByIdInTransaction(
    sqflite.Transaction txn,
    int id,
  ) async {
    return SplitTransactionSyncHelper.getSplitWithParticipantsInTransaction(
      txn,
      id,
    );
  }

  Future<List<SplitParticipantModel>> _getParticipantsBySplitIdInTransaction(
    sqflite.Transaction txn,
    int splitId,
  ) async {
    final maps = await txn.rawQuery(
      '''
      SELECT sp.*, c.name as contact_name, c.avatar as contact_avatar
      FROM split_participants sp
      LEFT JOIN contacts c ON sp.contact_id = c.id
      WHERE sp.split_id = ?
      ORDER BY sp.status ASC, c.name ASC
    ''',
      [splitId],
    );

    return maps.map((map) => SplitParticipantModel.fromMap(map)).toList();
  }

  // Get all split expenses with participants (with pagination)
  Future<List<SplitExpenseModel>> getAllSplits({
    int limit = 20,
    int offset = 0,
  }) async {
    final maps = await _dbHelper.query(
      'split_expenses',
      orderBy: _activityOrder,
      limit: limit,
      offset: offset,
    );

    return _splitsWithDetails(maps);
  }

  // Get split by ID with participants
  Future<SplitExpenseModel?> getSplitById(int id) async {
    final List<Map<String, dynamic>> maps = await _dbHelper.query(
      'split_expenses',
      where: 'id = ?',
      whereArgs: [id],
    );

    if (maps.isEmpty) return null;

    final split = SplitExpenseModel.fromMap(maps.first);
    final participants = await getParticipantsBySplitId(id);
    final bills = await getBillsBySplitId(id);
    final obligations =
        split.settlementMode == SplitExpenseModel.edgeLedgerSettlement
        ? await SplitSettlementStore.getObligations(
            await _dbHelper.database,
            id,
          )
        : <SplitObligationModel>[];

    return split.copyWith(
      participants: participants,
      bills: bills,
      obligations: obligations,
    );
  }

  /// A settled label can also mean that no transfers were ever needed.
  Future<bool> canEditFinancials(int splitId) async {
    final split = await getSplitById(splitId);
    if (split == null ||
        split.settlementMode != SplitExpenseModel.edgeLedgerSettlement ||
        (split.participants ?? []).any((person) => person.paid > 0)) {
      return false;
    }
    final db = await _dbHelper.database;
    final events = await db.rawQuery(
      '''
      SELECT e.id FROM split_payment_events e
      JOIN split_obligations o ON o.id = e.obligation_id
      WHERE o.split_id = ? LIMIT 1
    ''',
      [splitId],
    );
    if (events.isNotEmpty) return false;
    for (final table in ['contact_settlement_effects', 'split_review_audit']) {
      final rows = await db.query(
        table,
        columns: ['id'],
        where: 'split_id = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      if (rows.isNotEmpty) return false;
    }
    return true;
  }

  Future<void> updateSplitMetadata(
    int splitId,
    String title,
    String? description,
  ) {
    if (title.trim().isEmpty) {
      throw const FormatException('Enter a group expense title.');
    }
    return _dbHelper.transaction((txn) async {
      final rows = await txn.query(
        'split_expenses',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Group expense no longer exists.');
      final updatedAt = DateTime.now().toIso8601String();
      await txn.update(
        'split_expenses',
        {
          'title': title.trim(),
          'description': description?.trim(),
          'updated_at': updatedAt,
        },
        where: 'id = ?',
        whereArgs: [splitId],
      );
      await txn.update(
        'transactions',
        {'description': 'Split: ${title.trim()}', 'updated_at': updatedAt},
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      );
    });
  }

  // Get participants for a split
  Future<List<SplitParticipantModel>> getParticipantsBySplitId(
    int splitId,
  ) async {
    final List<Map<String, dynamic>> maps = await _dbHelper.rawQuery(
      '''
      SELECT sp.*, c.name as contact_name, c.avatar as contact_avatar
      FROM split_participants sp
      LEFT JOIN contacts c ON sp.contact_id = c.id
      WHERE sp.split_id = ?
      ORDER BY sp.status ASC, c.name ASC
    ''',
      [splitId],
    );

    return maps.map((map) => SplitParticipantModel.fromMap(map)).toList();
  }

  Future<List<SplitBillModel>> getBillsBySplitId(int splitId) async {
    final List<Map<String, dynamic>> maps = await _dbHelper.rawQuery(
      '''
      SELECT sb.*, c.name as paid_by_contact_name, c.avatar as paid_by_contact_avatar
      FROM split_bills sb
      LEFT JOIN contacts c ON sb.paid_by_contact_id = c.id
      WHERE sb.split_id = ?
      ORDER BY sb.date ASC, sb.id ASC
    ''',
      [splitId],
    );

    return _loadSharesForBills(
      maps.map((map) => SplitBillModel.fromMap(map)).toList(),
    );
  }

  // Get splits by status (with pagination)
  Future<List<SplitExpenseModel>> getSplitsByStatus(
    String status, {
    int limit = 20,
    int offset = 0,
  }) async {
    final maps = await _dbHelper.query(
      'split_expenses',
      where: 'status = ?',
      whereArgs: [status],
      orderBy: _activityOrder,
      limit: limit,
      offset: offset,
    );

    return _splitsWithDetails(maps);
  }

  // Search splits (with pagination)
  Future<List<SplitExpenseModel>> searchSplits(
    String query, {
    String? status,
    int limit = 20,
    int offset = 0,
  }) async {
    final whereParts = <String>['(title LIKE ? OR description LIKE ?)'];
    final args = <dynamic>['%${query.trim()}%', '%${query.trim()}%'];

    if (status != null) {
      whereParts.add('status = ?');
      args.add(status);
    }

    final maps = await _dbHelper.query(
      'split_expenses',
      where: whereParts.join(' AND '),
      whereArgs: args,
      orderBy: _activityOrder,
      limit: limit,
      offset: offset,
    );

    return _splitsWithDetails(maps);
  }

  // Get split count (with optional filters)
  Future<int> getSplitCount({String? status, String? searchQuery}) async {
    String query = 'SELECT COUNT(*) as count FROM split_expenses';
    final whereParts = <String>[];
    final args = <dynamic>[];

    if (status != null) {
      whereParts.add('status = ?');
      args.add(status);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      whereParts.add('(title LIKE ? OR description LIKE ?)');
      final searchTerm = '%${searchQuery.trim()}%';
      args.addAll([searchTerm, searchTerm]);
    }

    if (whereParts.isNotEmpty) {
      query += ' WHERE ${whereParts.join(' AND ')}';
    }

    final result = await _dbHelper.rawQuery(query, args);
    return (result.first['count'] as int?) ?? 0;
  }

  Future<List<SplitExpenseModel>> _splitsWithDetails(
    List<Map<String, dynamic>> maps,
  ) async {
    if (maps.isEmpty) return [];

    final splits = maps.map(SplitExpenseModel.fromMap).toList();
    final splitIds = splits
        .map((split) => split.id)
        .whereType<int>()
        .toList(growable: false);
    final participantsBySplitId = await _getParticipantsBySplitIds(splitIds);
    final billsBySplitId = await _getBillsBySplitIds(splitIds);
    final obligationsBySplitId = <int, List<SplitObligationModel>>{};
    final database = await _dbHelper.database;
    for (final split in splits) {
      if (split.settlementMode == SplitExpenseModel.edgeLedgerSettlement) {
        obligationsBySplitId[split.id!] =
            await SplitSettlementStore.getObligations(database, split.id!);
      }
    }

    return splits
        .map(
          (split) => split.copyWith(
            participants: participantsBySplitId[split.id] ?? const [],
            bills: billsBySplitId[split.id] ?? const [],
            obligations: obligationsBySplitId[split.id] ?? const [],
          ),
        )
        .toList(growable: false);
  }

  Future<Map<int, List<SplitParticipantModel>>> _getParticipantsBySplitIds(
    List<int> splitIds,
  ) async {
    if (splitIds.isEmpty) return {};

    final placeholders = List.filled(splitIds.length, '?').join(', ');
    final maps = await _dbHelper.rawQuery('''
      SELECT sp.*, c.name as contact_name, c.avatar as contact_avatar
      FROM split_participants sp
      LEFT JOIN contacts c ON sp.contact_id = c.id
      WHERE sp.split_id IN ($placeholders)
      ORDER BY sp.split_id ASC, sp.status ASC, c.name ASC
    ''', splitIds);

    final grouped = <int, List<SplitParticipantModel>>{};
    for (final map in maps) {
      final participant = SplitParticipantModel.fromMap(map);
      grouped.putIfAbsent(participant.splitId, () => []).add(participant);
    }

    return grouped;
  }

  Future<Map<int, List<SplitBillModel>>> _getBillsBySplitIds(
    List<int> splitIds,
  ) async {
    if (splitIds.isEmpty) return {};

    final placeholders = List.filled(splitIds.length, '?').join(', ');
    final maps = await _dbHelper.rawQuery('''
      SELECT sb.*, c.name as paid_by_contact_name, c.avatar as paid_by_contact_avatar
      FROM split_bills sb
      LEFT JOIN contacts c ON sb.paid_by_contact_id = c.id
      WHERE sb.split_id IN ($placeholders)
      ORDER BY sb.split_id ASC, sb.date ASC, sb.id ASC
    ''', splitIds);

    final bills = await _loadSharesForBills(
      maps.map((map) => SplitBillModel.fromMap(map)).toList(),
    );
    final grouped = <int, List<SplitBillModel>>{};
    for (final bill in bills) {
      grouped.putIfAbsent(bill.splitId, () => []).add(bill);
    }

    return grouped;
  }

  Future<List<SplitBillModel>> _loadSharesForBills(
    List<SplitBillModel> bills,
  ) async {
    final ids = bills.map((bill) => bill.id).whereType<int>().toList();
    if (ids.isEmpty) return bills;
    final byBill = <int, List<SplitBillShareModel>>{};
    for (var start = 0; start < ids.length; start += 500) {
      final chunk = ids.skip(start).take(500).toList();
      final placeholders = List.filled(chunk.length, '?').join(', ');
      final rows = await _dbHelper.rawQuery('''
      SELECT bill_id, contact_id, amount_paise
      FROM split_bill_shares
      WHERE bill_id IN ($placeholders)
      ORDER BY id ASC
    ''', chunk);
      for (final row in rows) {
        byBill
            .putIfAbsent(row['bill_id'] as int, () => [])
            .add(
              SplitBillShareModel(
                contactId: row['contact_id'] as int?,
                amountPaise: row['amount_paise'] as int,
              ),
            );
      }
    }
    return bills
        .map((bill) => bill.copyWith(shares: byBill[bill.id] ?? []))
        .toList();
  }

  void _assertLegacyNoAdjustments(
    SplitExpenseModel split,
    List<SplitBillModel>? bills,
  ) {
    if (split.discountInput != 0 ||
        split.discountAmountPaise != 0 ||
        (bills ?? const <SplitBillModel>[]).any(
          (bill) => bill.kind == SplitBillModel.gstKind,
        )) {
      throw const FormatException(
        'Receipt adjustments require itemized group shares.',
      );
    }
  }

  SplitExpenseModel _splitWithTotalsFromBills(
    SplitExpenseModel split,
    List<SplitBillModel>? bills,
  ) {
    if (bills == null || bills.isEmpty) return split;

    final totalAmount =
        split.allocationMode == SplitExpenseModel.perBillAllocation
        ? SplitBillAllocation.toRupees(
            bills.fold<int>(
              0,
              (sum, bill) => sum + SplitBillAllocation.toPaise(bill.amount),
            ),
          )
        : bills.fold<double>(0, (sum, bill) => sum + bill.amount);
    final paidByUser =
        split.allocationMode == SplitExpenseModel.perBillAllocation
        ? SplitBillAllocation.toRupees(
            bills.fold<int>(
              0,
              (sum, bill) =>
                  sum +
                  (bill.paidByUser
                      ? SplitBillAllocation.toPaise(bill.amount)
                      : 0),
            ),
          )
        : bills.fold<double>(
            0,
            (sum, bill) => bill.paidByUser ? sum + bill.amount : sum,
          );

    return split.copyWith(totalAmount: totalAmount, paidByUser: paidByUser);
  }

  List<SplitParticipantModel> _participantsWithExpensePaidFromBills(
    List<SplitParticipantModel> participants,
    List<SplitBillModel> bills,
  ) {
    final paidByContactId = <int, double>{};
    for (final bill in bills) {
      final contactId = bill.paidByContactId;
      if (bill.paidByUser || contactId == null) continue;

      paidByContactId.update(
        contactId,
        (amount) => amount + bill.amount,
        ifAbsent: () => bill.amount,
      );
    }

    return participants
        .map(
          (participant) => participant.copyWith(
            expensePaid: paidByContactId[participant.contactId] ?? 0,
          ),
        )
        .toList(growable: false);
  }

  List<SplitBillModel> _billsForSplit(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants, [
    List<SplitBillModel>? explicitBills,
  ]) {
    if (explicitBills != null && explicitBills.isNotEmpty) {
      return explicitBills
          .map(
            (bill) => bill.copyWith(
              splitId: split.id ?? bill.splitId,
              title: bill.title.trim().isEmpty ? split.title : bill.title,
              date: bill.date,
            ),
          )
          .toList(growable: false);
    }

    return _fallbackBillsForSplit(split, participants);
  }

  List<SplitBillModel> _fallbackBillsForSplit(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
  ) {
    final splitId = split.id ?? 0;
    final bills = <SplitBillModel>[];

    if (split.paidByUser > SplitSettlementCalculator.tolerance) {
      bills.add(
        SplitBillModel(
          splitId: splitId,
          title: split.title,
          amount: split.paidByUser,
          paidByUser: true,
          date: split.date,
          note: split.description,
          createdAt: split.createdAt,
          updatedAt: split.updatedAt,
        ),
      );
    }

    for (final participant in participants) {
      if (participant.expensePaid <= SplitSettlementCalculator.tolerance) {
        continue;
      }

      bills.add(
        SplitBillModel(
          splitId: splitId,
          title: split.title,
          amount: participant.expensePaid,
          paidByUser: false,
          paidByContactId: participant.contactId,
          date: split.date,
          note: split.description,
          createdAt: split.createdAt,
          updatedAt: split.updatedAt,
          paidByContactName: participant.contactName,
          paidByContactAvatar: participant.contactAvatar,
        ),
      );
    }

    if (bills.isEmpty &&
        split.totalAmount > SplitSettlementCalculator.tolerance) {
      bills.add(
        SplitBillModel(
          splitId: splitId,
          title: split.title,
          amount: split.totalAmount,
          paidByUser: true,
          date: split.date,
          note: split.description,
          createdAt: split.createdAt,
          updatedAt: split.updatedAt,
        ),
      );
    }

    return bills;
  }

  Future<void> _replaceBillsInTransaction(
    sqflite.Transaction txn,
    int splitId,
    List<SplitBillModel> bills,
  ) async {
    await txn.delete(
      'split_bills',
      where: 'split_id = ?',
      whereArgs: [splitId],
    );

    for (final bill in bills) {
      final billId = await txn.insert(
        'split_bills',
        bill.copyWith(splitId: splitId).toMap(),
      );
      for (final share in bill.shares) {
        await txn.insert('split_bill_shares', {
          'bill_id': billId,
          'contact_id': share.contactId,
          'amount_paise': share.amountPaise,
        });
      }
    }
  }

  // Update split expense
  Future<int> updateSplitExpense(SplitExpenseModel split) async {
    if (split.allocationMode == SplitExpenseModel.perBillAllocation) {
      throw StateError('Use the full bill update for per-bill expenses.');
    }
    final splitId = split.id;
    if (splitId == null) return 0;
    final participants = await getParticipantsBySplitId(splitId);
    await updateSplitWithParticipants(split, participants, split.bills);
    return 1;
  }

  Future<void> updateSplitWithParticipants(
    SplitExpenseModel split, [
    List<SplitParticipantModel>? participants,
    List<SplitBillModel>? bills,
  ]) async {
    final splitId = split.id;
    if (splitId == null) return;
    if (split.allocationMode == SplitExpenseModel.perBillAllocation &&
        (participants == null || bills == null)) {
      throw StateError('Per-bill updates require all participants and bills.');
    }

    await _dbHelper.transaction((txn) async {
      final existingParticipants = participants == null
          ? await _getParticipantsBySplitIdInTransaction(txn, splitId)
          : null;
      final participantsSource = participants ?? existingParticipants ?? [];
      var explicitBills = bills ?? split.bills;
      if (split.allocationMode != SplitExpenseModel.perBillAllocation) {
        _assertLegacyNoAdjustments(split, explicitBills);
      }
      final oldSplit = await _getSplitByIdInTransaction(txn, splitId);
      if (oldSplit == null) throw StateError('Group expense no longer exists.');
      if (oldSplit.allocationMode != split.allocationMode) {
        throw StateError(
          'Existing group expense allocation cannot be converted.',
        );
      }
      if (oldSplit.settlementMode != split.settlementMode) {
        throw StateError('The settlement ledger mode cannot be changed here.');
      }
      late SplitExpenseModel splitToSave;
      late List<SplitParticipantModel> participantsToSave;
      if (split.allocationMode == SplitExpenseModel.perBillAllocation) {
        final receipt = SplitReceiptAllocation.calculate(
          split,
          explicitBills ?? [],
          participantsSource,
        );
        splitToSave = receipt.split;
        explicitBills = receipt.bills;
        participantsToSave = receipt.participants;
      } else {
        splitToSave = _splitWithTotalsFromBills(split, explicitBills);
        participantsToSave = explicitBills == null
            ? participantsSource
            : _participantsWithExpensePaidFromBills(
                participantsSource,
                explicitBills,
              );
      }

      final oldParticipants = await _getParticipantsBySplitIdInTransaction(
        txn,
        splitId,
      );
      final hasPayments = oldParticipants.any((p) => p.paid > 0);
      final paymentEvents = await txn.rawQuery(
        '''SELECT e.id FROM split_payment_events e
           JOIN split_obligations o ON o.id = e.obligation_id
           WHERE o.split_id = ? LIMIT 1''',
        [splitId],
      );
      final effects = await txn.query(
        'contact_settlement_effects',
        columns: ['id'],
        where: 'split_id = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      final reviews = await txn.query(
        'split_review_audit',
        columns: ['id'],
        where: 'split_id = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      if (paymentEvents.isNotEmpty ||
          reviews.isNotEmpty ||
          hasPayments ||
          oldSplit.settlementMode ==
              SplitExpenseModel.reviewRequiredSettlement ||
          effects.isNotEmpty ||
          (oldSplit.settlementMode != SplitExpenseModel.edgeLedgerSettlement &&
              oldSplit.status == AppConstants.statusSettled)) {
        final metadataOnly = await _isMetadataOnlyUpdate(
          txn,
          oldSplit,
          oldParticipants,
          splitToSave,
          participantsToSave,
          explicitBills,
        );
        if (!metadataOnly) {
          throw StateError('Bills cannot be changed after settlement.');
        }
        final updatedAt = DateTime.now().toIso8601String();
        await txn.update(
          'split_expenses',
          {
            'title': split.title,
            'description': split.description,
            'updated_at': updatedAt,
          },
          where: 'id = ?',
          whereArgs: [splitId],
        );
        await txn.update(
          'transactions',
          {'description': 'Split: ${split.title}', 'updated_at': updatedAt},
          where: 'source_type = ? AND source_id = ?',
          whereArgs: [AppConstants.sourceTypeSplit, splitId],
        );
        for (final bill in explicitBills ?? <SplitBillModel>[]) {
          await txn.update(
            'split_bills',
            {'title': bill.title, 'note': bill.note, 'updated_at': updatedAt},
            where: 'id = ? AND split_id = ?',
            whereArgs: [bill.id, splitId],
          );
        }
        return;
      }

      final updatedAt = DateTime.now();
      if (oldSplit.settlementMode == SplitExpenseModel.edgeLedgerSettlement) {
        await txn.delete(
          'split_obligations',
          where: 'split_id = ?',
          whereArgs: [splitId],
        );
      }
      await txn.update(
        'split_expenses',
        splitToSave.copyWith(updatedAt: updatedAt).toMap(),
        where: 'id = ?',
        whereArgs: [splitId],
      );

      if (participants != null) {
        final oldByContact = {for (final p in oldParticipants) p.contactId: p};
        final newContacts = participantsToSave.map((p) => p.contactId).toSet();
        for (final old in oldParticipants) {
          if (!newContacts.contains(old.contactId)) {
            await txn.delete(
              'split_participants',
              where: 'id = ?',
              whereArgs: [old.id],
            );
          }
        }
        for (final participant in participantsToSave) {
          final existing = oldByContact[participant.contactId];
          final mapped = participant
              .copyWith(id: existing?.id, splitId: splitId)
              .toMap();
          if (existing == null) {
            await txn.insert('split_participants', mapped);
          } else {
            await txn.update(
              'split_participants',
              mapped,
              where: 'id = ?',
              whereArgs: [existing.id],
            );
          }
        }
      }

      await _replaceBillsInTransaction(
        txn,
        splitId,
        _billsForSplit(
          splitToSave.copyWith(id: splitId, updatedAt: updatedAt),
          participantsToSave,
          explicitBills,
        ),
      );

      if (oldSplit.settlementMode == SplitExpenseModel.edgeLedgerSettlement) {
        final savedParticipants = await _getParticipantsBySplitIdInTransaction(
          txn,
          splitId,
        );
        await SplitSettlementStore.replaceUnpaidObligations(
          txn,
          splitToSave.copyWith(id: splitId, updatedAt: updatedAt),
          savedParticipants,
        );
      }

      await _syncSplitTransactionsInTransaction(txn, splitId);
    });
  }

  Future<bool> _isMetadataOnlyUpdate(
    sqflite.Transaction txn,
    SplitExpenseModel oldSplit,
    List<SplitParticipantModel> oldParticipants,
    SplitExpenseModel incoming,
    List<SplitParticipantModel> newParticipants,
    List<SplitBillModel>? newBills,
  ) async {
    if (oldSplit.id == null ||
        (oldSplit.totalAmount - incoming.totalAmount).abs() > 0.000001 ||
        (oldSplit.paidByUser - incoming.paidByUser).abs() > 0.000001 ||
        oldSplit.discountMode != incoming.discountMode ||
        oldSplit.discountInput != incoming.discountInput ||
        oldSplit.discountAmountPaise != incoming.discountAmountPaise ||
        oldSplit.checkoutPayerContactId != incoming.checkoutPayerContactId ||
        oldSplit.checkoutPayerChosen != incoming.checkoutPayerChosen ||
        oldSplit.date != incoming.date ||
        oldSplit.settlementRouteMode != incoming.settlementRouteMode ||
        oldSplit.settlementMediatorContactId !=
            incoming.settlementMediatorContactId ||
        oldParticipants.length != newParticipants.length) {
      return false;
    }
    final oldByContact = {for (final p in oldParticipants) p.contactId: p};
    for (final participant in newParticipants) {
      final old = oldByContact[participant.contactId];
      if (old == null ||
          (old.shareAmount - participant.shareAmount).abs() > 0.000001 ||
          (old.expensePaid - participant.expensePaid).abs() > 0.000001 ||
          (old.paid - participant.paid).abs() > 0.000001) {
        return false;
      }
    }
    if (newBills == null) return true;
    final oldRows = await txn.query(
      'split_bills',
      where: 'split_id = ?',
      whereArgs: [oldSplit.id],
    );
    if (oldRows.length != newBills.length) return false;
    final oldById = {
      for (final row in oldRows) row['id'] as int: SplitBillModel.fromMap(row),
    };
    for (final bill in newBills) {
      final old = oldById[bill.id];
      if (old == null ||
          old.date != bill.date ||
          (old.amount - bill.amount).abs() > 0.000001 ||
          old.kind != bill.kind ||
          old.paidByUser != bill.paidByUser ||
          old.paidByContactId != bill.paidByContactId ||
          old.splitEqually != bill.splitEqually ||
          old.everyoneSelection != bill.everyoneSelection) {
        return false;
      }
      final oldShares = await txn.query(
        'split_bill_shares',
        where: 'bill_id = ?',
        whereArgs: [old.id],
      );
      if (oldShares.length != bill.shares.length) return false;
      final amounts = {
        for (final row in oldShares)
          row['contact_id'] as int?: row['amount_paise'] as int,
      };
      for (final share in bill.shares) {
        if (amounts[share.contactId] != share.amountPaise) return false;
      }
    }
    return true;
  }

  // Update participant
  Future<int> updateParticipant(SplitParticipantModel participant) async {
    return _dbHelper.transaction((txn) async {
      final rows = await txn.rawQuery(
        '''SELECT sp.split_id, se.settlement_mode
           FROM split_participants sp
           JOIN split_expenses se ON se.id = sp.split_id
           WHERE sp.id = ? LIMIT 1''',
        [participant.id],
      );
      if (rows.isEmpty) return 0;
      if (rows.single['settlement_mode'] != null ||
          rows.single['split_id'] != participant.splitId) {
        throw StateError('Use the full group expense save for participants.');
      }
      return txn.update(
        'split_participants',
        participant.toMap(),
        where: 'id = ?',
        whereArgs: [participant.id],
      );
    });
  }

  // Mark participant as paid - WITH FLOATING POINT PRECISION FIX
  Future<void> markParticipantAsPaid(int participantId, double amount) async {
    await _dbHelper.transaction((txn) async {
      final maps = await txn.query(
        'split_participants',
        where: 'id = ?',
        whereArgs: [participantId],
      );
      if (maps.isEmpty) return;

      final participant = SplitParticipantModel.fromMap(maps.first);
      final splitRows = await txn.query(
        'split_expenses',
        columns: ['settlement_mode'],
        where: 'id = ?',
        whereArgs: [participant.splitId],
      );
      if (splitRows.isNotEmpty && splitRows.first['settlement_mode'] != null) {
        throw StateError('Use a specific payer to recipient obligation.');
      }
      final amountToSettle = (participant.shareAmount - participant.expensePaid)
          .abs();
      final isFullyPaid = _isAmountFullyPaid(amount, amountToSettle);

      await txn.update(
        'split_participants',
        {'paid': amount, 'status': isFullyPaid ? 'paid' : 'pending'},
        where: 'id = ?',
        whereArgs: [participantId],
      );

      await _syncSplitTransactionsInTransaction(txn, participant.splitId);
    });
  }

  Future<void> recordObligationPayment(
    int obligationId,
    int amountPaise, {
    int? expectedRemainingPaise,
  }) async {
    await _dbHelper.transaction((txn) async {
      final rows = await txn.query(
        'split_obligations',
        columns: ['split_id'],
        where: 'id = ?',
        whereArgs: [obligationId],
      );
      if (rows.isEmpty) throw StateError('Obligation no longer exists.');
      final splitId = rows.single['split_id'] as int;
      await SplitSettlementStore.recordPayment(
        txn,
        obligationId: obligationId,
        amountPaise: amountPaise,
        sourceType: 'group_detail',
        expectedRemainingPaise: expectedRemainingPaise,
      );
      await _syncSplitTransactionsInTransaction(txn, splitId);
    });
  }

  Future<List<SplitPaymentEventModel>> getObligationPaymentEvents(
    int obligationId,
  ) async {
    final rows = await _dbHelper.rawQuery(
      '''
      SELECT * FROM split_payment_events
      WHERE obligation_id = ? ORDER BY datetime(date) ASC, id ASC
    ''',
      [obligationId],
    );
    return rows.map(SplitPaymentEventModel.fromMap).toList();
  }

  Future<void> reverseGroupPaymentEvent(int eventId, String reason) async {
    await _dbHelper.transaction((txn) async {
      final rows = await txn.rawQuery(
        '''
        SELECT e.source_type, o.split_id FROM split_payment_events e
        JOIN split_obligations o ON o.id = e.obligation_id WHERE e.id = ?
      ''',
        [eventId],
      );
      if (rows.isEmpty ||
          ![
            'group_detail',
            'group_bulk_confirmed',
            'legacy_review_manual',
          ].contains(rows.single['source_type'])) {
        throw StateError(
          'This payment is linked to contact settlement history and cannot be corrected here.',
        );
      }
      await SplitSettlementStore.reversePayment(
        txn,
        eventId: eventId,
        reason: reason,
      );
      await _syncSplitTransactionsInTransaction(
        txn,
        rows.single['split_id'] as int,
      );
    });
  }

  Future<List<SplitReviewEffect>> getReviewEffects(int splitId) async {
    final rows = await _dbHelper.rawQuery(
      '''
      SELECT e.id, e.amount, e.direction, cs.contact_id, cs.date,
             c.name AS contact_name
      FROM contact_settlement_effects e
      JOIN contact_settlements cs ON cs.id = e.settlement_id
      JOIN contacts c ON c.id = cs.contact_id
      WHERE e.split_id = ?
      ORDER BY datetime(cs.date) ASC, e.id ASC
    ''',
      [splitId],
    );
    return rows
        .map(
          (row) => SplitReviewEffect(
            id: row['id'] as int,
            contactId: row['contact_id'] as int,
            contactName: row['contact_name'] as String,
            amountPaise: SplitBillAllocation.toPaise(
              (row['amount'] as num).toDouble(),
            ),
            direction: row['direction'] as String,
            date: DateTime.parse(row['date'] as String),
          ),
        )
        .toList();
  }

  Future<void> completeSettlementReview(
    int splitId, {
    required Map<int, int> effectRouteOrders,
    required Map<int, int> manualPaidByRouteOrder,
    required String note,
    required bool acknowledgeBalanceCorrection,
  }) async {
    if (note.trim().isEmpty) {
      throw ArgumentError('Describe how the payments were verified.');
    }
    await _dbHelper.transaction((txn) async {
      final split = await _getSplitByIdInTransaction(txn, splitId);
      if (split == null ||
          split.settlementMode != SplitExpenseModel.reviewRequiredSettlement) {
        throw StateError('This expense is no longer awaiting review.');
      }
      final participants = split.participants ?? <SplitParticipantModel>[];
      final routes = SplitObligationCalculator.build(split, participants);
      final routesByOrder = {
        for (final route in routes) route.routeOrder: route,
      };
      final contactByParticipantId = {
        for (final p in participants) p.id: p.contactId,
      };
      final effects = await txn.rawQuery(
        '''
        SELECT e.*, cs.contact_id AS review_contact_id, cs.date AS review_date
        FROM contact_settlement_effects e
        JOIN contact_settlements cs ON cs.id = e.settlement_id
        WHERE e.split_id = ? ORDER BY e.id ASC
      ''',
        [splitId],
      );
      if (effectRouteOrders.length != effects.length ||
          effectRouteOrders.keys.any(
            (id) => !effects.any((effect) => effect['id'] == id),
          )) {
        throw StateError('Every linked contact payment must be assigned.');
      }
      final paidByRoute = <int, int>{};
      for (final effect in effects) {
        final routeOrder = effectRouteOrders[effect['id'] as int];
        final route = routesByOrder[routeOrder];
        if (route == null || !route.affectsUser) {
          throw StateError('Contact payment has no valid obligation.');
        }
        final contactParticipantId =
            route.fromParticipantId ?? route.toParticipantId;
        final contactId = contactByParticipantId[contactParticipantId];
        final direction = route.userReceives
            ? AppConstants.typeLend
            : AppConstants.typeBorrow;
        if (contactId != effect['review_contact_id'] ||
            direction != effect['direction']) {
          throw StateError(
            'Contact payment direction does not match the route.',
          );
        }
        final amount = SplitBillAllocation.toPaise(
          (effect['amount'] as num).toDouble(),
        );
        if (amount <= 0) throw StateError('Invalid historical payment amount.');
        paidByRoute.update(
          routeOrder!,
          (paid) => paid + amount,
          ifAbsent: () => amount,
        );
      }
      for (final entry in manualPaidByRouteOrder.entries) {
        if (!routesByOrder.containsKey(entry.key) || entry.value < 0) {
          throw ArgumentError('Invalid reviewed payment.');
        }
        paidByRoute.update(
          entry.key,
          (paid) => paid + entry.value,
          ifAbsent: () => entry.value,
        );
      }
      for (final route in routes) {
        if ((paidByRoute[route.routeOrder] ?? 0) > route.amountPaise) {
          throw StateError('Reviewed payments exceed an obligation.');
        }
      }
      final oldTransactions = await txn.query(
        'transactions',
        where: 'source_type = ? AND source_id = ?',
        whereArgs: [AppConstants.sourceTypeSplit, splitId],
      );
      final oldBalances = <String, int>{};
      for (final row in oldTransactions) {
        final key = '${row['contact_id']}:${row['type']}';
        final amount = SplitBillAllocation.toPaise(
          (row['amount'] as num).toDouble(),
        );
        oldBalances.update(
          key,
          (value) => value + amount,
          ifAbsent: () => amount,
        );
      }
      final newBalances = <String, int>{};
      for (final route in routes.where((item) => item.affectsUser)) {
        final remaining =
            route.amountPaise - (paidByRoute[route.routeOrder] ?? 0);
        if (remaining == 0) continue;
        final contactId =
            contactByParticipantId[route.fromParticipantId ??
                route.toParticipantId];
        final type = route.userReceives
            ? AppConstants.typeLend
            : AppConstants.typeBorrow;
        final key = '$contactId:$type';
        newBalances.update(
          key,
          (value) => value + remaining,
          ifAbsent: () => remaining,
        );
      }
      final balancesMatch =
          oldBalances.length == newBalances.length &&
          oldBalances.keys.every((key) => oldBalances[key] == newBalances[key]);
      if (!balancesMatch && !acknowledgeBalanceCorrection) {
        throw StateError(
          'The reviewed payments change a contact balance. '
          'Confirm the correction explicitly.',
        );
      }
      final originalParticipants = await txn.query(
        'split_participants',
        where: 'split_id = ?',
        whereArgs: [splitId],
      );
      final auditId = await txn.insert('split_review_audit', {
        'split_id': splitId,
        'original_participants_json': jsonEncode(originalParticipants),
        'original_effects_json': jsonEncode(effects),
        'original_transactions_json': jsonEncode(oldTransactions),
        'payment_assignments_json': jsonEncode({
          'effects': effectRouteOrders.map(
            (key, value) => MapEntry(key.toString(), value),
          ),
          'manual': manualPaidByRouteOrder.map(
            (key, value) => MapEntry(key.toString(), value),
          ),
          'balanceCorrectionAcknowledged': acknowledgeBalanceCorrection,
        }),
        'note': note.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });
      final obligationIdByOrder = <int, int>{};
      for (final route in routes) {
        obligationIdByOrder[route.routeOrder] = await txn.insert(
          'split_obligations',
          route.toMap(),
        );
      }
      for (final effect in effects) {
        final effectId = effect['id'] as int;
        final routeOrder = effectRouteOrders[effectId]!;
        final obligationId = obligationIdByOrder[routeOrder]!;
        await txn.insert('split_payment_events', {
          'obligation_id': obligationId,
          'amount_paise': SplitBillAllocation.toPaise(
            (effect['amount'] as num).toDouble(),
          ),
          'source_type': 'legacy_review_effect',
          'source_id': effectId,
          'date': effect['review_date'],
        });
        await txn.update(
          'contact_settlement_effects',
          {'split_obligation_id': obligationId},
          where: 'id = ?',
          whereArgs: [effectId],
        );
      }
      for (final entry in manualPaidByRouteOrder.entries) {
        if (entry.value <= 0) continue;
        await txn.insert('split_payment_events', {
          'obligation_id': obligationIdByOrder[entry.key],
          'amount_paise': entry.value,
          'source_type': 'legacy_review_manual',
          'source_id': auditId,
          'date': DateTime.now().toIso8601String(),
        });
      }
      await txn.update(
        'split_expenses',
        {
          'settlement_mode': SplitExpenseModel.edgeLedgerSettlement,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [splitId],
      );
      await _syncSplitTransactionsInTransaction(txn, splitId);
    });
  }

  // Get participant by ID
  Future<SplitParticipantModel?> getParticipantById(int id) async {
    final List<Map<String, dynamic>> maps = await _dbHelper.query(
      'split_participants',
      where: 'id = ?',
      whereArgs: [id],
    );

    if (maps.isEmpty) return null;
    return SplitParticipantModel.fromMap(maps.first);
  }

  /// Records all remaining obligations as settled for edge-ledger expenses.
  /// The legacy participant-paid path remains for pre-ledger expenses.
  Future<void> settleSplit(
    int splitId, {
    Map<int, int>? expectedRemainingPaiseByObligation,
  }) async {
    await _dbHelper.transaction((txn) async {
      final splitRows = await txn.query(
        'split_expenses',
        columns: ['settlement_mode'],
        where: 'id = ?',
        whereArgs: [splitId],
      );
      if (splitRows.isEmpty) {
        throw StateError('Group expense no longer exists.');
      }
      final mode = splitRows.single['settlement_mode'];
      if (mode == SplitExpenseModel.reviewRequiredSettlement) {
        throw StateError('This expense needs settlement review.');
      }
      if (mode == SplitExpenseModel.edgeLedgerSettlement) {
        final obligations = await SplitSettlementStore.getObligations(
          txn,
          splitId,
        );
        if (expectedRemainingPaiseByObligation != null) {
          final currentRemaining = {
            for (final obligation in obligations)
              if (obligation.remainingPaise > 0)
                obligation.id!: obligation.remainingPaise,
          };
          final expected = expectedRemainingPaiseByObligation;
          if (currentRemaining.length != expected.length ||
              expected.entries.any(
                (entry) => currentRemaining[entry.key] != entry.value,
              )) {
            throw StateError(
              'The remaining transfers changed. Refresh the expense and review them again.',
            );
          }
        }
        for (final obligation in obligations) {
          if (obligation.remainingPaise > 0) {
            await SplitSettlementStore.recordPayment(
              txn,
              obligationId: obligation.id!,
              amountPaise: obligation.remainingPaise,
              sourceType: 'group_bulk_confirmed',
              expectedRemainingPaise:
                  expectedRemainingPaiseByObligation?[obligation.id!],
            );
          }
        }
        await _syncSplitTransactionsInTransaction(txn, splitId);
        return;
      }
      if (expectedRemainingPaiseByObligation != null) {
        throw StateError('A route snapshot is invalid for this expense.');
      }
      final participants = await _getParticipantsBySplitIdInTransaction(
        txn,
        splitId,
      );

      // Mark each participant as fully settled in whichever direction applies.
      for (var participant in participants) {
        final amountToSettle =
            (participant.shareAmount - participant.expensePaid).abs();
        await txn.update(
          'split_participants',
          {'paid': amountToSettle, 'status': 'paid'},
          where: 'id = ?',
          whereArgs: [participant.id],
        );
      }

      // Update split status to settled
      await txn.update(
        'split_expenses',
        {'status': 'settled', 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [splitId],
      );
      await _deleteGeneratedTransactionsInTransaction(txn, splitId);
    });
  }

  // Delete split expense (cascade deletes participants)
  Future<int> deleteSplit(int id) async {
    return _dbHelper.transaction((txn) async {
      final historical = await txn.rawQuery(
        '''
        SELECT se.status, se.settlement_mode,
          COALESCE((SELECT SUM(sp.paid) FROM split_participants sp
            WHERE sp.split_id = se.id), 0) AS recorded_paid
        FROM split_expenses se WHERE se.id = ?
      ''',
        [id],
      );
      if (historical.isNotEmpty &&
          historical.single['settlement_mode'] ==
              SplitExpenseModel.reviewRequiredSettlement &&
          (historical.single['status'] == AppConstants.statusSettled ||
              (historical.single['recorded_paid'] as num).toDouble() > 0)) {
        throw StateError(
          'Review historical payments before deleting this expense.',
        );
      }
      final payments = await txn.rawQuery(
        '''
        SELECT e.id FROM split_payment_events e
        JOIN split_obligations o ON o.id = e.obligation_id
        WHERE o.split_id = ? LIMIT 1''',
        [id],
      );
      if (payments.isNotEmpty) {
        throw StateError(
          'A group expense with recorded payments cannot be deleted.',
        );
      }
      final settlementEffects = await txn.query(
        'contact_settlement_effects',
        columns: ['id'],
        where: 'split_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (settlementEffects.isNotEmpty) {
        throw StateError(
          'A group expense linked to a contact settlement cannot be deleted.',
        );
      }
      final reviews = await txn.query(
        'split_review_audit',
        columns: ['id'],
        where: 'split_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (reviews.isNotEmpty) {
        throw StateError('A reviewed group expense cannot be deleted.');
      }
      await txn.delete(
        'split_obligations',
        where: 'split_id = ?',
        whereArgs: [id],
      );
      await _deleteGeneratedTransactionsInTransaction(txn, id);

      await txn.delete('split_bills', where: 'split_id = ?', whereArgs: [id]);

      // First delete all participants
      await txn.delete(
        'split_participants',
        where: 'split_id = ?',
        whereArgs: [id],
      );

      // Then delete the split
      return txn.delete('split_expenses', where: 'id = ?', whereArgs: [id]);
    });
  }

  // Get splits by date range
  Future<List<SplitExpenseModel>> getSplitsByDateRange(
    DateTime startDate,
    DateTime endDate, {
    int limit = 20,
    int offset = 0,
  }) async {
    final maps = await _dbHelper.query(
      'split_expenses',
      where: 'date BETWEEN ? AND ?',
      whereArgs: [startDate.toIso8601String(), endDate.toIso8601String()],
      orderBy: 'date DESC',
      limit: limit,
      offset: offset,
    );

    return _splitsWithDetails(maps);
  }

  // Get summary
  Future<Map<String, double>> getSplitSummary() async {
    final expenseResult = await _dbHelper.rawQuery('''
    SELECT 
      SUM(CASE WHEN status != 'settled' AND settlement_mode != 'review_required'
        THEN paid_by_user ELSE 0 END) as total_paid_by_user,
      SUM(CASE WHEN status != 'settled' AND settlement_mode != 'review_required'
        THEN (total_amount - paid_by_user) ELSE 0 END) as total_owed
    FROM split_expenses
  ''');

    final linkedTransactionResult = await _dbHelper.rawQuery(
      '''
    SELECT 
      COALESCE(SUM(CASE WHEN type = 'lend' THEN amount ELSE 0 END), 0) as total_receivable,
      COALESCE(SUM(CASE WHEN type = 'borrow' THEN amount ELSE 0 END), 0) as total_payable
    FROM transactions
    WHERE source_type = ?
      AND transaction_category = ?
      AND source_id IN (SELECT id FROM split_expenses
        WHERE settlement_mode = 'edge_ledger')
  ''',
      [AppConstants.sourceTypeSplit, AppConstants.categorySplit],
    );

    final fallbackParticipantResult = await _dbHelper.rawQuery('''
    SELECT 
      COALESCE(SUM(MAX(sp.share_amount - sp.expense_paid - sp.paid, 0)), 0) as total_receivable
    FROM split_expenses se
    INNER JOIN split_participants sp ON se.id = sp.split_id
    WHERE se.status != 'settled'
      AND se.settlement_mode NOT IN ('edge_ledger', 'review_required')
  ''');

    final totalPaidByUser =
        (expenseResult.first['total_paid_by_user'] as num?)?.toDouble() ?? 0.0;
    final totalOwed =
        (expenseResult.first['total_owed'] as num?)?.toDouble() ?? 0.0;
    var totalReceivable =
        (linkedTransactionResult.first['total_receivable'] as num?)
            ?.toDouble() ??
        0.0;
    final totalPayable =
        (linkedTransactionResult.first['total_payable'] as num?)?.toDouble() ??
        0.0;

    if (totalReceivable == 0 && totalPayable == 0) {
      totalReceivable =
          (fallbackParticipantResult.first['total_receivable'] as num?)
              ?.toDouble() ??
          0.0;
    }

    return {
      'total_paid_by_user': totalPaidByUser,
      'total_owed': totalOwed,
      'total_receivable': totalReceivable,
      'total_payable': totalPayable,
    };
  }

  // Get pending amount from a specific contact
  Future<double> getPendingAmountFromContact(int contactId) async {
    final result = await _dbHelper.rawQuery(
      '''
      SELECT COALESCE(SUM(o.amount_paise -
        COALESCE((SELECT SUM(e.amount_paise) FROM split_payment_events e
          WHERE e.obligation_id = o.id), 0)), 0) AS pending_paise
      FROM split_obligations o
      JOIN split_participants p ON p.id = o.from_participant_id
      WHERE p.contact_id = ?
    ''',
      [contactId],
    );

    return ((result.first['pending_paise'] as num?)?.toDouble() ?? 0.0) / 100;
  }

  // Get splits where contact is a participant
  Future<List<SplitExpenseModel>> getSplitsByContact(
    int contactId, {
    int limit = 20,
    int offset = 0,
  }) async {
    final maps = await _dbHelper.rawQuery(
      '''
      SELECT DISTINCT se.*
      FROM split_expenses se
      INNER JOIN split_participants sp ON se.id = sp.split_id
      WHERE sp.contact_id = ?
      ORDER BY se.updated_at DESC, se.created_at DESC, se.id DESC
      LIMIT ? OFFSET ?
    ''',
      [contactId, limit, offset],
    );

    return _splitsWithDetails(maps);
  }

  // Bulk update participants for a split
  Future<void> updateSplitParticipants(
    int splitId,
    List<SplitParticipantModel> participants,
  ) async {
    final split = await getSplitById(splitId);
    if (split == null) return;
    if (split.allocationMode == SplitExpenseModel.perBillAllocation) {
      throw StateError('Per-bill expenses require a full bill update.');
    }
    await updateSplitWithParticipants(
      split,
      participants,
      _fallbackBillsForSplit(split, participants),
    );
  }

  // Get recent splits
  Future<List<SplitExpenseModel>> getRecentSplits({int limit = 5}) async {
    return await getAllSplits(limit: limit, offset: 0);
  }

  // Get splits statistics
  Future<Map<String, dynamic>> getSplitStatistics() async {
    final result = await _dbHelper.rawQuery('''
      SELECT 
        COUNT(*) as total_splits,
        COUNT(CASE WHEN status = 'pending' AND settlement_mode != 'review_required'
          THEN 1 END) as pending_splits,
        COUNT(CASE WHEN status = 'settled' AND settlement_mode != 'review_required'
          THEN 1 END) as settled_splits,
        COUNT(CASE WHEN settlement_mode = 'review_required'
          THEN 1 END) as review_splits,
        SUM(total_amount) as total_amount,
        AVG(total_amount) as avg_amount
      FROM split_expenses
    ''');

    return {
      'total_splits': (result.first['total_splits'] as int?) ?? 0,
      'pending_splits': (result.first['pending_splits'] as int?) ?? 0,
      'settled_splits': (result.first['settled_splits'] as int?) ?? 0,
      'review_splits': (result.first['review_splits'] as int?) ?? 0,
      'total_amount': (result.first['total_amount'] as num?)?.toDouble() ?? 0.0,
      'avg_amount': (result.first['avg_amount'] as num?)?.toDouble() ?? 0.0,
    };
  }
}

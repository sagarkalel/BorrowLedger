import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/core/utils/split_receipt_allocation.dart';

/// New group expenses allocate in paise so each bill has an exact total.
class SplitBillAllocation {
  static int toPaise(double amount) => (amount * 100).round();

  static double toRupees(int paise) => paise / 100;

  static int? parsePaise(String value) {
    final trimmed = value.trim();
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) return null;
    final parts = trimmed.split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null) return null;
    final fractional = parts.length == 1
        ? 0
        : int.parse(parts.last.padRight(2, '0'));
    return whole * 100 + fractional;
  }

  static List<SplitBillShareModel> equalShares(
    int amountPaise,
    Iterable<int?> people,
  ) {
    final ordered = people.toSet().toList()
      ..sort((a, b) => (a ?? -1).compareTo(b ?? -1));
    if (ordered.isEmpty) return const [];
    final base = amountPaise ~/ ordered.length;
    final remainder = amountPaise % ordered.length;
    return [
      for (var i = 0; i < ordered.length; i++)
        SplitBillShareModel(
          contactId: ordered[i],
          amountPaise: base + (i < remainder ? 1 : 0),
        ),
    ];
  }

  static void validateBills(
    List<SplitBillModel> bills,
    List<SplitParticipantModel> participants,
  ) {
    if (bills.isEmpty) throw const FormatException('Add at least one bill.');
    final contacts = participants.map((p) => p.contactId).toSet();
    if (contacts.isEmpty || contacts.length != participants.length) {
      throw const FormatException(
        'Select unique group members before adding bills.',
      );
    }
    for (final bill in bills) {
      if (!bill.amount.isFinite) {
        throw const FormatException('Each bill needs a valid amount.');
      }
      final amountPaise = toPaise(bill.amount);
      if ((bill.amount * 100 - amountPaise).abs() > 0.000001 ||
          bill.title.trim().isEmpty ||
          amountPaise <= 0) {
        throw const FormatException('Each bill needs a name and amount.');
      }
      if (!bill.paidByUser && !contacts.contains(bill.paidByContactId)) {
        throw const FormatException('Choose a group member who paid the bill.');
      }
      if (bill.shares.isEmpty) {
        throw const FormatException(
          'Select at least one person for each bill.',
        );
      }
      final seen = <int?>{};
      var total = 0;
      for (final share in bill.shares) {
        if (!seen.add(share.contactId) ||
            (share.contactId != null && !contacts.contains(share.contactId)) ||
            share.amountPaise < 0) {
          throw const FormatException('A bill has an invalid person or share.');
        }
        total += share.amountPaise;
      }
      if (bill.everyoneSelection &&
          (seen.length != contacts.length + 1 ||
              !seen.contains(null) ||
              !seen.containsAll(contacts))) {
        throw const FormatException('Everyone bill is missing a group member.');
      }
      if (total != amountPaise) {
        throw const FormatException('Bill shares must equal the bill amount.');
      }
      if (bill.splitEqually) {
        final expected = equalShares(amountPaise, seen);
        for (final share in expected) {
          if (bill.shares
                  .firstWhere((s) => s.contactId == share.contactId)
                  .amountPaise !=
              share.amountPaise) {
            throw const FormatException('Equal bill shares are out of date.');
          }
        }
      }
    }
  }

  static Map<int, int> contactTotals(List<SplitBillModel> bills) {
    final result = <int, int>{};
    for (final bill in bills) {
      for (final share in bill.shares) {
        final contactId = share.contactId;
        if (contactId == null) continue;
        result.update(
          contactId,
          (amount) => amount + share.amountPaise,
          ifAbsent: () => share.amountPaise,
        );
      }
    }
    return result;
  }

  /// Validate new-format bill allocations before a backup replaces local data.
  /// Old backups have no per-bill expenses and pass unchanged.
  static void validateBackupRows(Map<String, List<Map<String, dynamic>>> rows) {
    try {
      final sharesByBill = <int, List<SplitBillShareModel>>{};
      for (final row in rows['split_bill_shares'] ?? const []) {
        sharesByBill
            .putIfAbsent(row['bill_id'] as int, () => [])
            .add(
              SplitBillShareModel(
                contactId: row['contact_id'] as int?,
                amountPaise: row['amount_paise'] as int,
              ),
            );
      }
      final billsBySplit = <int, List<SplitBillModel>>{};
      for (final row in rows['split_bills'] ?? const []) {
        final bill = SplitBillModel.fromMap(row);
        billsBySplit
            .putIfAbsent(bill.splitId, () => [])
            .add(bill.copyWith(shares: sharesByBill[bill.id] ?? []));
      }
      final participantsBySplit = <int, List<SplitParticipantModel>>{};
      for (final row in rows['split_participants'] ?? const []) {
        final participant = SplitParticipantModel.fromMap(row);
        participantsBySplit
            .putIfAbsent(participant.splitId, () => [])
            .add(participant);
      }
      for (final row in rows['split_expenses'] ?? const []) {
        if (row['allocation_mode'] != SplitExpenseModel.perBillAllocation) {
          final oldBills = billsBySplit[row['id']] ?? <SplitBillModel>[];
          if (((row['discount_input'] as num?)?.toInt() ?? 0) != 0 ||
              ((row['discount_amount_paise'] as num?)?.toInt() ?? 0) != 0 ||
              oldBills.any((bill) => bill.kind == SplitBillModel.gstKind)) {
            throw const FormatException(
              'Legacy group expenses cannot contain receipt adjustments.',
            );
          }
          continue;
        }
        final id = row['id'] as int;
        final bills = billsBySplit[id] ?? <SplitBillModel>[];
        final participants =
            participantsBySplit[id] ?? <SplitParticipantModel>[];
        final receipt = SplitReceiptAllocation.calculate(
          SplitExpenseModel.fromMap(row),
          bills,
          participants,
        );
        if (toPaise(receipt.split.totalAmount) !=
                toPaise((row['total_amount'] as num).toDouble()) ||
            toPaise(receipt.split.paidByUser) !=
                toPaise((row['paid_by_user'] as num).toDouble()) ||
            receipt.split.discountAmountPaise !=
                ((row['discount_amount_paise'] as num?)?.toInt() ?? 0)) {
          throw const FormatException('Group totals do not match bills.');
        }
        final calculatedByContact = {
          for (final participant in receipt.participants)
            participant.contactId: participant,
        };
        for (final participant in participants) {
          final calculated = calculatedByContact[participant.contactId]!;
          if (toPaise(calculated.shareAmount) !=
                  toPaise(participant.shareAmount) ||
              toPaise(calculated.expensePaid) !=
                  toPaise(participant.expensePaid)) {
            throw const FormatException(
              'Participant totals do not match bills.',
            );
          }
        }
        for (var index = 0; index < bills.length; index++) {
          if (bills[index].kind != SplitBillModel.gstKind) continue;
          final actual = {
            for (final share in bills[index].shares)
              share.contactId: share.amountPaise,
          };
          final expected = {
            for (final share in receipt.bills[index].shares)
              share.contactId: share.amountPaise,
          };
          if (actual.length != expected.length ||
              actual.keys.any((key) => actual[key] != expected[key])) {
            throw const FormatException('GST shares do not match item shares.');
          }
        }
      }
    } catch (_) {
      throw const FormatException('Backup has invalid group bill shares.');
    }
  }
}

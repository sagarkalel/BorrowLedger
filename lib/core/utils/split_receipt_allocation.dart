import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/data/models/split_model.dart';

class SplitReceiptResult {
  final SplitExpenseModel split;
  final List<SplitBillModel> bills;
  final List<SplitParticipantModel> participants;

  const SplitReceiptResult(this.split, this.bills, this.participants);
}

/// The single source of truth for new, itemized group expenses.
class SplitReceiptAllocation {
  static int discountPaise(SplitExpenseModel split, int subtotalPaise) {
    if (split.discountMode == SplitExpenseModel.discountAmount) {
      if (split.discountInput < 0) {
        throw const FormatException('Enter a valid discount amount.');
      }
      return split.discountInput;
    }
    if (split.discountMode != SplitExpenseModel.discountPercent ||
        split.discountInput < 0 ||
        split.discountInput > 10000) {
      throw const FormatException('Enter a discount from 0% to 100%.');
    }
    return (subtotalPaise * split.discountInput + 5000) ~/ 10000;
  }

  static SplitReceiptResult calculate(
    SplitExpenseModel split,
    List<SplitBillModel> sourceBills,
    List<SplitParticipantModel> participants,
  ) {
    final items = sourceBills
        .where((bill) => bill.kind == SplitBillModel.itemKind)
        .toList();
    final gstBills = sourceBills
        .where((bill) => bill.kind == SplitBillModel.gstKind)
        .toList();
    if (items.isEmpty ||
        gstBills.length > 1 ||
        items.length + gstBills.length != sourceBills.length) {
      throw const FormatException('Add items and at most one GST amount.');
    }
    final contacts = participants.map((person) => person.contactId).toSet();
    if (contacts.length != participants.length || contacts.isEmpty) {
      throw const FormatException('Select unique group members.');
    }
    SplitBillAllocation.validateBills(items, participants);
    final subtotal = items.fold<int>(
      0,
      (sum, bill) => sum + SplitBillAllocation.toPaise(bill.amount),
    );
    final discount = discountPaise(split, subtotal);
    if (discount > subtotal) {
      throw const FormatException('Discount exceeds the item subtotal.');
    }
    final checkoutPayer = split.checkoutPayerContactId;
    final payers = items
        .map((bill) => bill.paidByUser ? null : bill.paidByContactId)
        .toSet();
    if ((discount > 0 || gstBills.isNotEmpty) &&
        payers.length > 1 &&
        !split.checkoutPayerChosen) {
      throw const FormatException('Choose who paid at checkout.');
    }
    if (checkoutPayer != null && !contacts.contains(checkoutPayer)) {
      throw const FormatException('Choose a current group member who paid.');
    }

    final itemShares = <int?, int>{null: 0, for (final id in contacts) id: 0};
    for (final bill in items) {
      for (final share in bill.shares) {
        itemShares.update(
          share.contactId,
          (old) => old + share.amountPaise,
          ifAbsent: () => share.amountPaise,
        );
      }
    }
    final discountShares = _proportional(discount, itemShares);
    final preTaxShares = {
      for (final entry in itemShares.entries)
        entry.key: entry.value - (discountShares[entry.key] ?? 0),
    };
    final gst = gstBills.isEmpty
        ? 0
        : SplitBillAllocation.toPaise(gstBills.single.amount);
    final gstShares = _proportional(
      gst,
      preTaxShares.values.every((amount) => amount == 0)
          ? itemShares
          : preTaxShares,
    );
    final bills = [
      for (final bill in sourceBills)
        if (bill.kind == SplitBillModel.gstKind)
          bill.copyWith(
            paidByUser: checkoutPayer == null,
            paidByContactId: checkoutPayer,
            clearPaidByContactId: checkoutPayer == null,
            splitEqually: false,
            everyoneSelection: true,
            shares: [
              for (final id in _orderedIds(itemShares.keys))
                SplitBillShareModel(
                  contactId: id,
                  amountPaise: gstShares[id] ?? 0,
                ),
            ],
          )
        else
          bill,
    ];
    SplitBillAllocation.validateBills(bills, participants);

    final shares = {
      for (final id in itemShares.keys)
        id: (preTaxShares[id] ?? 0) + (gstShares[id] ?? 0),
    };
    final paid = <int?, int>{null: 0, for (final id in contacts) id: 0};
    for (final bill in bills) {
      final payer = bill.paidByUser ? null : bill.paidByContactId;
      paid.update(
        payer,
        (old) => old + SplitBillAllocation.toPaise(bill.amount),
      );
    }
    paid.update(checkoutPayer, (old) => old - discount);
    if (paid.values.any((amount) => amount < 0) ||
        shares.values.any((amount) => amount < 0)) {
      throw const FormatException(
        'Discount exceeds the checkout payer payment.',
      );
    }
    final total = subtotal + gst - discount;
    if (shares.values.fold<int>(0, (sum, amount) => sum + amount) != total ||
        paid.values.fold<int>(0, (sum, amount) => sum + amount) != total) {
      throw const FormatException('Group totals do not balance.');
    }
    final calculatedParticipants = participants.map((person) {
      final share = shares[person.contactId] ?? 0;
      final contribution = paid[person.contactId] ?? 0;
      final due = (share - contribution).abs();
      final alreadyPaid = SplitBillAllocation.toPaise(person.paid);
      if (alreadyPaid < 0 || alreadyPaid > due) {
        throw const FormatException('A saved payment exceeds the new balance.');
      }
      return person.copyWith(
        shareAmount: SplitBillAllocation.toRupees(share),
        expensePaid: SplitBillAllocation.toRupees(contribution),
        status: due == 0 || alreadyPaid == due
            ? AppConstants.statusPaid
            : AppConstants.statusPending,
      );
    }).toList();
    return SplitReceiptResult(
      split.copyWith(
        totalAmount: SplitBillAllocation.toRupees(total),
        paidByUser: SplitBillAllocation.toRupees(paid[null] ?? 0),
        discountAmountPaise: discount,
      ),
      bills,
      calculatedParticipants,
    );
  }

  static List<int?> _orderedIds(Iterable<int?> ids) =>
      ids.toSet().toList()..sort((a, b) => (a ?? -1).compareTo(b ?? -1));

  static Map<int?, int> _proportional(int amount, Map<int?, int> weights) {
    final result = {for (final id in weights.keys) id: 0};
    if (amount == 0) return result;
    final totalWeight = weights.values.fold<int>(
      0,
      (sum, value) => sum + value,
    );
    if (totalWeight <= 0) {
      throw const FormatException('GST needs at least one item share.');
    }
    final remainders = <int?, int>{};
    var assigned = 0;
    for (final id in _orderedIds(weights.keys)) {
      final numerator = amount * weights[id]!;
      result[id] = numerator ~/ totalWeight;
      remainders[id] = numerator % totalWeight;
      assigned += result[id]!;
    }
    final order = _orderedIds(weights.keys)
      ..sort((a, b) {
        final byRemainder = remainders[b]!.compareTo(remainders[a]!);
        return byRemainder != 0 ? byRemainder : (a ?? -1).compareTo(b ?? -1);
      });
    for (var i = 0; i < amount - assigned; i++) {
      result[order[i]] = result[order[i]]! + 1;
    }
    return result;
  }
}

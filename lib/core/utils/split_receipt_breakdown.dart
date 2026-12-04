import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/data/models/split_model.dart';

class SplitPersonReceiptBreakdown {
  final int? contactId;
  final int itemsPaise;
  final int discountPaise;
  final int gstPaise;
  final int totalPaise;

  const SplitPersonReceiptBreakdown({
    required this.contactId,
    required this.itemsPaise,
    required this.discountPaise,
    required this.gstPaise,
    required this.totalPaise,
  });
}

/// Reads the exact saved shares. Returns null rather than displaying a partial
/// or misleading explanation when an older or incomplete receipt lacks shares.
class SplitReceiptBreakdown {
  static int? _exactPaise(double amount) {
    if (!amount.isFinite) return null;
    final paise = SplitBillAllocation.toPaise(amount);
    return (amount * 100 - paise).abs() <= 0.000001 ? paise : null;
  }

  static List<SplitPersonReceiptBreakdown>? fromReceipt(
    SplitExpenseModel split,
    List<SplitBillModel> bills,
    List<SplitParticipantModel> participants,
  ) {
    if (split.allocationMode != SplitExpenseModel.perBillAllocation ||
        participants.isEmpty ||
        split.discountAmountPaise < 0) {
      return null;
    }
    final ids = <int?>{null, ...participants.map((p) => p.contactId)};
    if (ids.length != participants.length + 1) return null;
    final items = <int?, int>{for (final id in ids) id: 0};
    final gst = <int?, int>{for (final id in ids) id: 0};
    var itemTotal = 0;
    var gstTotal = 0;
    var itemCount = 0;
    var gstCount = 0;
    for (final bill in bills) {
      final billAmount = _exactPaise(bill.amount);
      if (billAmount == null || billAmount <= 0 || bill.shares.isEmpty) {
        return null;
      }
      final target = switch (bill.kind) {
        SplitBillModel.itemKind => items,
        SplitBillModel.gstKind => gst,
        _ => null,
      };
      if (target == null) return null;
      if (bill.kind == SplitBillModel.gstKind) {
        gstCount++;
        gstTotal += billAmount;
      } else {
        itemCount++;
        itemTotal += billAmount;
      }
      final seen = <int?>{};
      var sharesTotal = 0;
      for (final share in bill.shares) {
        if (!ids.contains(share.contactId) ||
            !seen.add(share.contactId) ||
            share.amountPaise < 0) {
          return null;
        }
        target[share.contactId] = target[share.contactId]! + share.amountPaise;
        sharesTotal += share.amountPaise;
      }
      if (sharesTotal != billAmount) return null;
    }
    if (itemCount == 0 ||
        gstCount > 1 ||
        (split.discountAmountPaise == 0 && gstTotal == 0)) {
      return null;
    }
    final total = _exactPaise(split.totalAmount);
    if (total == null ||
        total != itemTotal - split.discountAmountPaise + gstTotal) {
      return null;
    }
    final finalShares = <int?, int>{};
    var participantTotal = 0;
    for (final person in participants) {
      final share = _exactPaise(person.shareAmount);
      if (share == null || share < 0) return null;
      finalShares[person.contactId] = share;
      participantTotal += share;
    }
    finalShares[null] = total - participantTotal;
    if (finalShares[null]! < 0) return null;
    var discountTotal = 0;
    final rows = <SplitPersonReceiptBreakdown>[];
    for (final id in <int?>[null, ...participants.map((p) => p.contactId)]) {
      final itemShare = items[id]!;
      final gstShare = gst[id]!;
      final finalShare = finalShares[id]!;
      final discountShare = itemShare + gstShare - finalShare;
      if (discountShare < 0 || discountShare > itemShare) return null;
      discountTotal += discountShare;
      rows.add(
        SplitPersonReceiptBreakdown(
          contactId: id,
          itemsPaise: itemShare,
          discountPaise: discountShare,
          gstPaise: gstShare,
          totalPaise: finalShare,
        ),
      );
    }
    return discountTotal == split.discountAmountPaise ? rows : null;
  }
}

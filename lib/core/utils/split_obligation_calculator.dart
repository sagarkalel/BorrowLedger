import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/data/models/split_model.dart';

class SplitObligationCalculator {
  static List<SplitObligationModel> build(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
  ) {
    if (participants.any((participant) => participant.id == null)) {
      throw StateError('Participants must be saved before routing payments.');
    }
    final ordered = [...participants]..sort((a, b) => a.id!.compareTo(b.id!));

    final total = SplitBillAllocation.toPaise(split.totalAmount);
    final userPaid = SplitBillAllocation.toPaise(split.paidByUser);
    final participantShares = ordered.fold<int>(
      0,
      (sum, participant) =>
          sum + SplitBillAllocation.toPaise(participant.shareAmount),
    );
    final userShare = total - participantShares;
    if (userShare < 0 || userPaid < 0 || userPaid > total) {
      throw StateError('Group expense totals are inconsistent.');
    }

    final debtors = <_Party>[];
    final creditors = <_Party>[];
    void addNet(int? id, int net) {
      if (net < 0) debtors.add(_Party(id, -net));
      if (net > 0) creditors.add(_Party(id, net));
    }

    addNet(null, userPaid - userShare);
    for (final participant in ordered) {
      addNet(
        participant.id,
        SplitBillAllocation.toPaise(participant.expensePaid) -
            SplitBillAllocation.toPaise(participant.shareAmount),
      );
    }
    final totalDebt = debtors.fold<int>(0, (sum, party) => sum + party.amount);
    final totalCredit = creditors.fold<int>(
      0,
      (sum, party) => sum + party.amount,
    );
    if (totalDebt != totalCredit) {
      throw StateError('Group expense payers and shares do not balance.');
    }

    final mediatorId =
        split.settlementRouteMode == AppConstants.splitRouteMediator
        ? split.settlementMediatorContactId == null
              ? null
              : ordered
                    .where(
                      (participant) =>
                          participant.contactId ==
                          split.settlementMediatorContactId,
                    )
                    .firstOrNull
                    ?.id
        : null;
    if (split.settlementRouteMode == AppConstants.splitRouteMediator &&
        split.settlementMediatorContactId != null &&
        mediatorId == null) {
      throw StateError('The settlement mediator is no longer in this group.');
    }
    final useMediator =
        split.settlementRouteMode == AppConstants.splitRouteMediator;

    final routes = <SplitObligationModel>[];
    void addRoute(int? from, int? to, int amount) {
      if (from == to || amount <= 0) return;
      routes.add(
        SplitObligationModel(
          splitId: split.id ?? 0,
          fromParticipantId: from,
          toParticipantId: to,
          amountPaise: amount,
          routeOrder: routes.length,
        ),
      );
    }

    var debtorIndex = 0;
    var creditorIndex = 0;
    while (debtorIndex < debtors.length && creditorIndex < creditors.length) {
      final debtor = debtors[debtorIndex];
      final creditor = creditors[creditorIndex];
      final amount = debtor.amount < creditor.amount
          ? debtor.amount
          : creditor.amount;
      if (useMediator && debtor.id != mediatorId && creditor.id != mediatorId) {
        addRoute(debtor.id, mediatorId, amount);
        addRoute(mediatorId, creditor.id, amount);
      } else {
        addRoute(debtor.id, creditor.id, amount);
      }
      debtor.amount -= amount;
      creditor.amount -= amount;
      if (debtor.amount == 0) debtorIndex++;
      if (creditor.amount == 0) creditorIndex++;
    }
    if (debtorIndex != debtors.length || creditorIndex != creditors.length) {
      throw StateError('A group settlement route could not be completed.');
    }

    final merged = <String, SplitObligationModel>{};
    for (final route in routes) {
      final key =
          '${route.fromParticipantId ?? 'you'}>'
          '${route.toParticipantId ?? 'you'}';
      final previous = merged[key];
      merged[key] = previous == null
          ? route
          : previous.copyWith(
              amountPaise: previous.amountPaise + route.amountPaise,
            );
    }
    return merged.values.toList();
  }

  static int totalExpected(List<SplitObligationModel> obligations) =>
      obligations.fold(0, (sum, obligation) => sum + obligation.amountPaise);

  static int totalPaid(List<SplitObligationModel> obligations) =>
      obligations.fold(0, (sum, obligation) => sum + obligation.paidPaise);

  /// Positive means the current user is owed money.
  static int userBalance(List<SplitObligationModel> obligations) =>
      obligations.fold(0, (sum, obligation) {
        final remaining = obligation.remainingPaise;
        if (obligation.toParticipantId == null) return sum + remaining;
        if (obligation.fromParticipantId == null) return sum - remaining;
        return sum;
      });
}

class _Party {
  final int? id;
  int amount;
  _Party(this.id, this.amount);
}

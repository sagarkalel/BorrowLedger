import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_obligation_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:flutter_test/flutter_test.dart';

SplitExpenseModel _expense(
  double total,
  double userPaid, {
  String route = 'optimized',
  int? mediator,
}) => SplitExpenseModel(
  id: 7,
  title: 'Lunch',
  totalAmount: total,
  paidByUser: userPaid,
  date: DateTime(2026, 11, 5),
  status: AppConstants.statusPending,
  settlementRouteMode: route,
  settlementMediatorContactId: mediator,
);

SplitParticipantModel _person(int id, double share, double billPaid) =>
    SplitParticipantModel(
      id: id,
      splitId: 7,
      contactId: id,
      shareAmount: share,
      expensePaid: billPaid,
      status: AppConstants.statusPending,
    );

void main() {
  test('your payment to Aadarsh leaves the other two obligations open', () {
    final routes = SplitObligationCalculator.build(_expense(400, 0), [
      _person(1, 100, 0),
      _person(2, 100, 0),
      _person(3, 100, 400),
    ]);
    expect(routes.length, 3);
    expect(SplitObligationCalculator.totalExpected(routes), 30000);
    final yours = routes.singleWhere((r) => r.fromParticipantId == null);
    expect(yours.toParticipantId, 3);
    expect(yours.amountPaise, 10000);
    final after = routes
        .map((r) => identical(r, yours) ? r.copyWith(paidPaise: 10000) : r)
        .toList();
    expect(SplitObligationCalculator.totalPaid(after), 10000);
    expect(SplitObligationCalculator.userBalance(after), 0);
    expect(after.where((r) => r.remainingPaise == 10000).length, 2);
  });

  test('multiple payers route exact paise with payer not sharing', () {
    final routes = SplitObligationCalculator.build(_expense(0.03, 0.02), [
      _person(1, 0.01, 0.01),
      _person(2, 0.02, 0),
    ]);
    expect(SplitObligationCalculator.totalExpected(routes), 2);
    expect(routes.single.fromParticipantId, 2);
    expect(routes.single.toParticipantId, null);
    expect(routes.single.amountPaise, 2);
  });

  test('mediator creates fixed directed hops', () {
    final routes = SplitObligationCalculator.build(
      _expense(300, 0, route: AppConstants.splitRouteMediator, mediator: 2),
      [_person(1, 100, 0), _person(2, 100, 0), _person(3, 0, 300)],
    );
    expect(
      routes.any((r) => r.fromParticipantId == null && r.toParticipantId == 2),
      isTrue,
    );
    expect(
      routes.any((r) => r.fromParticipantId == 2 && r.toParticipantId == 3),
      isTrue,
    );
  });

  test('missing mediator cannot silently change the payment route', () {
    expect(
      () => SplitObligationCalculator.build(
        _expense(100, 0, route: AppConstants.splitRouteMediator, mediator: 9),
        [_person(1, 100, 100)],
      ),
      throwsStateError,
    );
  });

  test('no debt creates no obligation', () {
    expect(
      SplitObligationCalculator.build(_expense(100, 100), [_person(1, 0, 0)]),
      isEmpty,
    );
  });
}

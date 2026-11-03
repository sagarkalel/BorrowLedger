import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/core/utils/split_settlement_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime(2026, 11, 2);

  SplitBillModel bill({
    required int paise,
    required bool paidByUser,
    int? paidByContactId,
    required List<SplitBillShareModel> shares,
    bool equally = true,
  }) => SplitBillModel(
    splitId: 1,
    title: 'Soft drink',
    amount: SplitBillAllocation.toRupees(paise),
    paidByUser: paidByUser,
    paidByContactId: paidByContactId,
    date: date,
    shares: shares,
    splitEqually: equally,
    everyoneSelection: false,
  );

  SplitParticipantModel participant(int id) => SplitParticipantModel(
    splitId: 1,
    contactId: id,
    shareAmount: 0,
    status: 'pending',
  );

  test('equal bills allocate exactly across selected people only', () {
    final two = SplitBillAllocation.equalShares(201, [1, 2]);
    expect(two.map((share) => share.amountPaise), [101, 100]);
    final four = SplitBillAllocation.equalShares(1, [null, 1, 2, 3]);
    expect(four.map((share) => share.amountPaise), [1, 0, 0, 0]);
    final bills = [
      bill(
        paise: 200,
        paidByUser: true,
        shares: SplitBillAllocation.equalShares(200, [1, 2]),
      ),
      bill(
        paise: 800,
        paidByUser: false,
        paidByContactId: 3,
        shares: SplitBillAllocation.equalShares(800, [null, 1, 2, 3]),
      ),
    ];
    SplitBillAllocation.validateBills(bills, [
      participant(1),
      participant(2),
      participant(3),
    ]);
    expect(SplitBillAllocation.contactTotals(bills), {1: 300, 2: 300, 3: 200});
  });

  test('one through four sharers receive every paise in a stable order', () {
    for (var count = 1; count <= 4; count++) {
      final people = <int?>[null, 3, 1, 2].take(count).toList();
      final shares = SplitBillAllocation.equalShares(101, people);
      expect(shares.length, count);
      expect(shares.fold<int>(0, (sum, share) => sum + share.amountPaise), 101);
      expect(
        shares.map((share) => share.contactId),
        SplitBillAllocation.equalShares(
          101,
          people.reversed,
        ).map((share) => share.contactId),
      );
    }
  });

  test('invalid sharers, payers, and everyone selection are rejected', () {
    final members = [participant(1), participant(2)];
    expect(
      () => SplitBillAllocation.validateBills([
        bill(
          paise: 100,
          paidByUser: false,
          paidByContactId: 3,
          shares: SplitBillAllocation.equalShares(100, [null, 1]),
        ),
      ], members),
      throwsFormatException,
    );
    expect(
      () => SplitBillAllocation.validateBills([
        bill(
          paise: 100,
          paidByUser: true,
          shares: SplitBillAllocation.equalShares(100, [null, 3]),
        ),
      ], members),
      throwsFormatException,
    );
    expect(
      () => SplitBillAllocation.validateBills([
        bill(
          paise: 100,
          paidByUser: true,
          shares: SplitBillAllocation.equalShares(100, [null, 1]),
        ).copyWith(everyoneSelection: true),
      ], members),
      throwsFormatException,
    );
  });

  test(
    'manual shares must cover the bill exactly and payer may be excluded',
    () {
      final shares = [
        const SplitBillShareModel(contactId: null, amountPaise: 75),
        const SplitBillShareModel(contactId: 1, amountPaise: 125),
      ];
      final valid = bill(
        paise: 200,
        paidByUser: false,
        paidByContactId: 2,
        shares: shares,
        equally: false,
      );
      SplitBillAllocation.validateBills(
        [valid],
        [participant(1), participant(2)],
      );
      expect(
        () => SplitBillAllocation.validateBills(
          [
            bill(
              paise: 201,
              paidByUser: false,
              paidByContactId: 2,
              shares: shares,
              equally: false,
            ),
          ],
          [participant(1), participant(2)],
        ),
        throwsFormatException,
      );
    },
  );

  test('one-paisa debts produce a settlement route', () {
    final split = SplitExpenseModel(
      title: 'Tiny bill',
      totalAmount: 0.01,
      paidByUser: 0.01,
      date: date,
      status: 'pending',
      allocationMode: SplitExpenseModel.perBillAllocation,
    );
    final debtor = participant(1).copyWith(shareAmount: 0.01);
    final routes = SplitSettlementCalculator.calculateRouteEntries(split, [
      debtor,
    ]);
    expect(routes, hasLength(1));
    expect(routes.single.amount, 0.01);
  });

  test('old rows default to legacy allocation without bill shares', () {
    final split = SplitExpenseModel.fromMap({
      'id': 1,
      'title': 'Old',
      'total_amount': 100.0,
      'paid_by_user': 100.0,
      'date': date.toIso8601String(),
      'status': 'pending',
      'created_at': date.toIso8601String(),
      'updated_at': date.toIso8601String(),
    });
    expect(split.allocationMode, SplitExpenseModel.legacyAllocation);
    final oldBill = SplitBillModel.fromMap({
      'id': 2,
      'split_id': 1,
      'title': 'Old',
      'amount': 100.0,
      'paid_by_user': 1,
      'date': date.toIso8601String(),
      'created_at': date.toIso8601String(),
      'updated_at': date.toIso8601String(),
    });
    expect(oldBill.shares, isEmpty);
  });

  test('backup validation preserves new shares and accepts old backups', () {
    final split = SplitExpenseModel(
      id: 1,
      title: 'Lunch',
      totalAmount: 1,
      paidByUser: 1,
      date: date,
      status: 'pending',
      allocationMode: SplitExpenseModel.perBillAllocation,
    );
    final item = bill(
      paise: 100,
      paidByUser: true,
      shares: const [SplitBillShareModel(contactId: 1, amountPaise: 100)],
    ).copyWith(id: 7);
    final rows = <String, List<Map<String, dynamic>>>{
      'split_expenses': [split.toMap()],
      'split_participants': [participant(1).copyWith(shareAmount: 1).toMap()],
      'split_bills': [item.toMap()],
      'split_bill_shares': [
        {'bill_id': 7, 'contact_id': 1, 'amount_paise': 100},
      ],
    };
    SplitBillAllocation.validateBackupRows(rows);
    expect(
      () => SplitBillAllocation.validateBackupRows({
        ...rows,
        'split_bill_shares': [],
      }),
      throwsFormatException,
    );
    SplitBillAllocation.validateBackupRows({
      'split_expenses': [
        split
            .copyWith(allocationMode: SplitExpenseModel.legacyAllocation)
            .toMap(),
      ],
    });
  });
}

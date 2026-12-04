import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_breakdown.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime(2026, 12, 1);

  SplitExpenseModel split({
    int discount = 0,
    String mode = SplitExpenseModel.discountAmount,
    int? checkoutPayer,
  }) => SplitExpenseModel(
    title: 'Lunch',
    totalAmount: 0,
    paidByUser: 0,
    date: date,
    status: 'pending',
    allocationMode: SplitExpenseModel.perBillAllocation,
    discountMode: mode,
    discountInput: discount,
    checkoutPayerContactId: checkoutPayer,
    checkoutPayerChosen: checkoutPayer != null,
  );

  SplitParticipantModel person(int id) => SplitParticipantModel(
    splitId: 0,
    contactId: id,
    shareAmount: 0,
    status: 'pending',
  );

  SplitBillModel item(
    int paise,
    List<SplitBillShareModel> shares, {
    int? payer,
  }) => SplitBillModel(
    splitId: 0,
    title: 'Food',
    amount: paise / 100,
    paidByUser: payer == null,
    paidByContactId: payer,
    date: date,
    shares: shares,
    splitEqually: false,
    everyoneSelection: false,
  );

  SplitBillModel gst(int paise) => SplitBillModel(
    splitId: 0,
    title: 'GST',
    kind: SplitBillModel.gstKind,
    amount: paise / 100,
    paidByUser: true,
    date: date,
  );

  test('discount and GST follow unequal pre-tax shares exactly', () {
    final result = SplitReceiptAllocation.calculate(
      split(discount: 8000),
      [
        item(60000, const [
          SplitBillShareModel(contactId: null, amountPaise: 30000),
          SplitBillShareModel(contactId: 1, amountPaise: 30000),
        ]),
        item(20000, const [
          SplitBillShareModel(contactId: null, amountPaise: 20000),
        ]),
        gst(3600),
      ],
      [person(1)],
    );
    expect(result.split.totalAmount, 756);
    expect(result.split.paidByUser, 756);
    expect(result.split.discountAmountPaise, 8000);
    expect(result.participants.single.shareAmount, 283.50);
    expect(
      result.bills.last.shares.firstWhere((s) => s.contactId == 1).amountPaise,
      1350,
    );
    expect(
      result.bills.last.shares
          .firstWhere((s) => s.contactId == null)
          .amountPaise,
      2250,
    );
    final breakdown = SplitReceiptBreakdown.fromReceipt(
      result.split,
      result.bills,
      result.participants,
    )!;
    expect(breakdown.first.itemsPaise, 50000);
    expect(breakdown.first.discountPaise, 5000);
    expect(breakdown.first.gstPaise, 2250);
    expect(breakdown.first.totalPaise, 47250);
    expect(breakdown.last.itemsPaise, 30000);
    expect(breakdown.last.discountPaise, 3000);
    expect(breakdown.last.gstPaise, 1350);
    expect(breakdown.last.totalPaise, 28350);
  });

  test('checkout payer carries discount and GST with multiple item payers', () {
    final result = SplitReceiptAllocation.calculate(
      split(discount: 5000, checkoutPayer: 1),
      [
        item(10000, const [
          SplitBillShareModel(contactId: null, amountPaise: 10000),
        ]),
        item(10000, const [
          SplitBillShareModel(contactId: 1, amountPaise: 10000),
        ], payer: 1),
        gst(2000),
      ],
      [person(1)],
    );
    expect(result.split.totalAmount, 170);
    expect(result.split.paidByUser, 100);
    expect(result.participants.single.expensePaid, 70);
    expect(result.participants.single.shareAmount, 85);
    expect(result.bills.last.paidByContactId, 1);
  });

  test('percentage recalculates from changed item subtotal', () {
    final first = SplitReceiptAllocation.calculate(
      split(discount: 1250, mode: SplitExpenseModel.discountPercent),
      [
        item(80000, SplitBillAllocation.equalShares(80000, [null, 1])),
      ],
      [person(1)],
    );
    final changed = SplitReceiptAllocation.calculate(
      first.split,
      [
        item(100000, SplitBillAllocation.equalShares(100000, [null, 1])),
      ],
      [person(1)],
    );
    expect(first.split.discountAmountPaise, 10000);
    expect(changed.split.discountAmountPaise, 12500);
    expect(
      SplitReceiptBreakdown.fromReceipt(
        changed.split,
        changed.bills,
        changed.participants,
      )!.map((row) => row.discountPaise),
      [6250, 6250],
    );
  });

  test('full discount uses original shares to divide remaining GST', () {
    final result = SplitReceiptAllocation.calculate(
      split(discount: 10000),
      [
        item(10000, const [
          SplitBillShareModel(contactId: null, amountPaise: 6000),
          SplitBillShareModel(contactId: 1, amountPaise: 4000),
        ]),
        gst(100),
      ],
      [person(1)],
    );
    expect(result.split.totalAmount, 1);
    expect(result.participants.single.shareAmount, 0.40);
    final breakdown = SplitReceiptBreakdown.fromReceipt(
      result.split,
      result.bills,
      result.participants,
    )!;
    expect(breakdown.map((row) => row.discountPaise), [6000, 4000]);
    expect(breakdown.map((row) => row.gstPaise), [60, 40]);
  });

  test('one-paisa adjustments assign every paisa deterministically', () {
    final result = SplitReceiptAllocation.calculate(
      split(discount: 1),
      [
        item(3, const [
          SplitBillShareModel(contactId: null, amountPaise: 1),
          SplitBillShareModel(contactId: 1, amountPaise: 2),
        ]),
        gst(1),
      ],
      [person(1)],
    );
    expect(result.split.totalAmount, 0.03);
    expect(result.participants.single.shareAmount, 0.01);
    expect(
      result.bills.last.shares
          .firstWhere((share) => share.contactId == 1)
          .amountPaise,
      0,
    );
    final breakdown = SplitReceiptBreakdown.fromReceipt(
      result.split,
      result.bills,
      result.participants,
    )!;
    expect(breakdown.map((row) => row.discountPaise), [0, 1]);
    expect(breakdown.map((row) => row.gstPaise), [1, 0]);
    expect(breakdown.map((row) => row.totalPaise), [2, 1]);
  });

  test('breakdown refuses mismatched or legacy saved shares', () {
    final result = SplitReceiptAllocation.calculate(
      split(discount: 100),
      [
        item(1000, SplitBillAllocation.equalShares(1000, [null, 1])),
      ],
      [person(1)],
    );
    expect(
      SplitReceiptBreakdown.fromReceipt(
        result.split.copyWith(totalAmount: 9.01),
        result.bills,
        result.participants,
      ),
      isNull,
    );
    expect(
      SplitReceiptBreakdown.fromReceipt(
        result.split.copyWith(
          allocationMode: SplitExpenseModel.legacyAllocation,
        ),
        result.bills,
        result.participants,
      ),
      isNull,
    );
  });

  test('breakdown gives a non-ordering participant zero adjustment', () {
    final result = SplitReceiptAllocation.calculate(
      split(discount: 300),
      [
        item(2000, const [
          SplitBillShareModel(contactId: null, amountPaise: 1000),
          SplitBillShareModel(contactId: 1, amountPaise: 1000),
        ]),
        gst(100),
      ],
      [person(1), person(2)],
    );
    final breakdown = SplitReceiptBreakdown.fromReceipt(
      result.split,
      result.bills,
      result.participants,
    )!;
    expect(breakdown.last.contactId, 2);
    expect(breakdown.last.itemsPaise, 0);
    expect(breakdown.last.discountPaise, 0);
    expect(breakdown.last.gstPaise, 0);
    expect(breakdown.last.totalPaise, 0);
  });

  test('mixed payers require an explicit checkout selection', () {
    expect(
      () => SplitReceiptAllocation.calculate(
        split(discount: 1),
        [
          item(100, const [
            SplitBillShareModel(contactId: null, amountPaise: 100),
          ]),
          item(100, const [
            SplitBillShareModel(contactId: 1, amountPaise: 100),
          ], payer: 1),
        ],
        [person(1)],
      ),
      throwsFormatException,
    );
  });

  test('rejects a discount larger than the checkout payer contribution', () {
    expect(
      () => SplitReceiptAllocation.calculate(
        split(discount: 15000, checkoutPayer: 1),
        [
          item(20000, const [
            SplitBillShareModel(contactId: null, amountPaise: 20000),
          ]),
          item(1000, const [
            SplitBillShareModel(contactId: 1, amountPaise: 1000),
          ], payer: 1),
        ],
        [person(1)],
      ),
      throwsFormatException,
    );
  });
}

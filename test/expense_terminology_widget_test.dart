import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_receipt_allocation.dart';
import 'package:borrow_ledger/data/models/contact_model.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/models/transaction_model.dart';
import 'package:borrow_ledger/data/repositories/contact_repository.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:borrow_ledger/data/repositories/transaction_repository.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/cubit/borrow_lend_cubit.dart';
import 'package:borrow_ledger/presentation/cubit/split_cubit.dart';
import 'package:borrow_ledger/presentation/screens/add_split_screen.dart';
import 'package:borrow_ledger/presentation/screens/add_transaction_screen.dart';
import 'package:borrow_ledger/presentation/widgets/add_transaction_menu.dart';
import 'package:borrow_ledger/presentation/widgets/contact_summary_card.dart';
import 'package:borrow_ledger/presentation/widgets/app_dialog_components.dart';
import 'package:borrow_ledger/presentation/widgets/custom_text_field.dart';
import 'package:borrow_ledger/presentation/widgets/transaction_list_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeContactRepository extends ContactRepository {
  @override
  Future<List<ContactModel>> getContactsForPicker() async => [
    ContactModel(id: 1, name: 'Rahul', phone: '9999999999'),
  ];

  @override
  Future<ContactSummary?> getContactById(int contactId) async {
    if (contactId != 1) return null;
    return ContactSummary(
      contact: ContactModel(id: 1, name: 'Rahul', phone: '9999999999'),
      transactionCount: 0,
      totalLent: 0,
      totalBorrowed: 0,
      netBalance: 0,
      lastTransactionDate: null,
    );
  }

  @override
  Future<ContactModel?> getContactByPhone(String phone) async => null;

  @override
  Future<List<ContactSummary>> getAllContacts({
    int? limit,
    int? offset,
  }) async => [];
}

class _ManyContactRepository extends _FakeContactRepository {
  @override
  Future<List<ContactModel>> getContactsForPicker() async => [
    ContactModel(id: 1, name: 'Alex'),
    ContactModel(id: 2, name: 'Sam'),
    ContactModel(id: 3, name: 'Priya'),
  ];
}

class _DuplicateContactRepository extends _FakeContactRepository {
  @override
  Future<List<ContactModel>> getContactsForPicker() async => [
    ContactModel(id: 1, name: 'Alex', phone: '1111111111'),
    ContactModel(id: 2, name: 'Sam', phone: '2222222222'),
    ContactModel(id: 3, name: 'Samuel', phone: '222 222 2222'),
  ];
}

Widget _localizedApp(Widget home, {TextScaler? textScaler}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => textScaler == null
        ? child!
        : MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
    home: home,
  );
}

Future<void> _openSummaryRow(WidgetTester tester, String key) async {
  final row = find.byKey(ValueKey(key));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

SplitExpenseModel _billCardSplit(
  int billCount, {
  bool legacy = false,
  bool longLabels = false,
  double billAmount = 100,
}) {
  final date = DateTime(2026, 11, 2);
  final payerName = longLabels
      ? 'A contact with a very long name that should remain accessible'
      : 'Alex';
  final amountPaise = (billAmount * 100).round();
  final contactSharePaise = amountPaise ~/ 2;
  final bills = [
    for (var index = 0; index < billCount; index++)
      SplitBillModel(
        id: index + 1,
        splitId: 1,
        title: longLabels
            ? 'A very long bill name that should remain accessible'
            : 'Bill ${index + 1}',
        amount: billAmount,
        paidByUser: false,
        paidByContactId: 1,
        paidByContactName: payerName,
        date: date,
        shares: legacy
            ? const []
            : [
                SplitBillShareModel(
                  contactId: null,
                  amountPaise: amountPaise - contactSharePaise,
                ),
                SplitBillShareModel(
                  contactId: 1,
                  amountPaise: contactSharePaise,
                ),
              ],
      ),
  ];
  return SplitExpenseModel(
    id: 1,
    title: 'Dinner',
    totalAmount: billCount * billAmount,
    paidByUser: 0,
    date: date,
    status: AppConstants.statusPending,
    allocationMode: legacy
        ? SplitExpenseModel.legacyAllocation
        : SplitExpenseModel.perBillAllocation,
    participants: [
      SplitParticipantModel(
        splitId: 1,
        contactId: 1,
        contactName: payerName,
        shareAmount: billCount * contactSharePaise / 100,
        expensePaid: billCount * billAmount,
        status: AppConstants.statusPending,
      ),
    ],
    bills: bills,
  );
}

SplitExpenseModel _fourPersonBillSplit() {
  final date = DateTime(2026, 11, 2);
  return SplitExpenseModel(
    id: 2,
    title: 'Lunch',
    totalAmount: 400,
    paidByUser: 400,
    date: date,
    status: AppConstants.statusPending,
    allocationMode: SplitExpenseModel.perBillAllocation,
    participants: [
      for (var id = 1; id <= 3; id++)
        SplitParticipantModel(
          splitId: 2,
          contactId: id,
          contactName: ['Alex', 'Sam', 'Priya'][id - 1],
          shareAmount: 100,
          status: AppConstants.statusPending,
        ),
    ],
    bills: [
      SplitBillModel(
        id: 2,
        splitId: 2,
        title: 'Food',
        amount: 400,
        paidByUser: true,
        date: date,
        shares: const [
          SplitBillShareModel(contactId: null, amountPaise: 10000),
          SplitBillShareModel(contactId: 1, amountPaise: 10000),
          SplitBillShareModel(contactId: 2, amountPaise: 10000),
          SplitBillShareModel(contactId: 3, amountPaise: 10000),
        ],
      ),
    ],
  );
}

void main() {
  testWidgets('add menu uses the final expense terminology', (tester) async {
    await tester.pumpWidget(
      _localizedApp(
        Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showAddTransactionMenu(context, () {}),
              child: const Text('Open menu'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open menu'));
    await tester.pumpAndSettle();

    expect(find.text('What do you want to add?'), findsOneWidget);
    expect(find.text('Udhari'), findsOneWidget);
    expect(
      find.text('Items or services bought or sold on credit.'),
      findsOneWidget,
    );
    expect(find.text('Expense with Someone'), findsOneWidget);
    expect(
      find.text('You paid for them or they paid for you.'),
      findsOneWidget,
    );
    expect(find.text('Group Expense'), findsOneWidget);
    expect(
      find.text('Split one expense with multiple people.'),
      findsOneWidget,
    );
  });

  testWidgets('shared expense form uses clear payer choices', (tester) async {
    final contactRepository = _FakeContactRepository();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ContactRepository>.value(value: contactRepository),
        ],
        child: BlocProvider(
          create: (_) =>
              BorrowLendCubit(TransactionRepository(), SplitRepository()),
          child: _localizedApp(
            AddTransactionScreen(
              transactionType: AppConstants.typeLend,
              transactionCategory: AppConstants.categorySharedSpend,
              prefilledContactId: 1,
              prefilledContactName: 'Rahul',
              prefilledContactPhone: '9999999999',
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('I paid for them'), findsOneWidget);
    expect(find.text('Rahul paid for me'), findsOneWidget);
    expect(
      find.text('Record a payment made for you or by you.'),
      findsOneWidget,
    );
    expect(find.text('We shared the cost'), findsOneWidget);
    expect(find.text('Amount paid for them *'), findsOneWidget);
    expect(find.text('Split equally'), findsNothing);

    await tester.tap(find.text('Rahul paid for me'));
    await tester.pumpAndSettle();

    expect(find.text('Amount paid for you *'), findsOneWidget);
    expect(find.textContaining('You owe Rahul'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(find.text('Split equally'), findsOneWidget);
    expect(find.text('Total bill amount *'), findsOneWidget);
  });

  testWidgets('split opened from a contact preselects that participant', (
    tester,
  ) async {
    final contactRepository = _FakeContactRepository();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ContactRepository>.value(value: contactRepository),
        ],
        child: BlocProvider(
          create: (_) => SplitCubit(SplitRepository()),
          child: _localizedApp(const AddSplitScreen(prefilledContactId: 1)),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byTooltip('Remove Rahul'), findsOneWidget);
    expect(find.text('No participants added'), findsNothing);
    expect(find.text('Bills in this group expense'), findsOneWidget);
  });

  testWidgets('adding several people updates only Everyone bills', (
    tester,
  ) async {
    final base = _billCardSplit(2, billAmount: 120);
    final split = base.copyWith(
      bills: [
        base.bills![0],
        base.bills![1].copyWith(everyoneSelection: false, splitEqually: false),
      ],
    );
    await tester.pumpWidget(
      RepositoryProvider<ContactRepository>.value(
        value: _ManyContactRepository(),
        child: _localizedApp(AddSplitScreen(split: split)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.widgetWithIcon(FilledButton, Icons.person_add_rounded),
    );
    await tester.pumpAndSettle();
    expect(find.text('Added'), findsOneWidget);
    await tester.tap(find.text('Sam'));
    await tester.tap(find.text('Priya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2 people'));
    await tester.pumpAndSettle();

    expect(find.text('Sharing: You, Alex, Sam, Priya'), findsOneWidget);
    expect(find.text('Sharing: You, Alex'), findsOneWidget);
    expect(find.text('Others ₹ 240'), findsOneWidget);
    expect(find.byTooltip('Remove Sam'), findsOneWidget);
    expect(find.byTooltip('Remove Priya'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'receipt dialogs apply, cancel, validate, and remove adjustments',
    (tester) async {
      await tester.pumpWidget(
        _localizedApp(AddSplitScreen(split: _billCardSplit(1))),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('group-summary-info')),
      );
      await tester.tap(find.byKey(const ValueKey('group-summary-info')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Discount is shared based on each person'),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('group-discount-amount')), findsNothing);
      expect(find.byKey(const ValueKey('group-gst')), findsNothing);
      await _openSummaryRow(tester, 'group-add-discount');
      await tester.enterText(
        find.byKey(const ValueKey('group-discount-amount')),
        '10',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-add-discount')), findsOneWidget);
      expect(find.text('₹ 100'), findsWidgets);

      await _openSummaryRow(tester, 'group-add-discount');
      await tester.enterText(
        find.byKey(const ValueKey('group-discount-amount')),
        '10',
      );
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-add-discount')), findsOneWidget);

      await _openSummaryRow(tester, 'group-add-discount');
      await tester.enterText(
        find.byKey(const ValueKey('group-discount-amount')),
        '200',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Discount exceeds'), findsOneWidget);
      expect(find.byKey(const ValueKey('group-add-discount')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('group-discount-amount')),
        '10',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-edit-discount')), findsOneWidget);
      expect(find.byKey(const ValueKey('group-discount-amount')), findsNothing);
      expect(find.text('₹ 90'), findsWidgets);

      await _openSummaryRow(tester, 'group-add-gst');
      expect(
        find.textContaining('If GST is already listed as a bill'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const ValueKey('group-gst')), '5');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-edit-gst')), findsOneWidget);
      expect(find.byKey(const ValueKey('group-gst')), findsNothing);
      expect(find.text('₹ 95'), findsWidgets);
      expect(find.text('₹ 47.50'), findsWidgets);
      final summary = find.byKey(const ValueKey('group-bill-summary'));
      final subtotal = find.descendant(
        of: summary,
        matching: find.text('₹ 100'),
      );
      final discount = find.descendant(
        of: find.byKey(const ValueKey('group-edit-discount')),
        matching: find.text('-₹ 10'),
      );
      final gst = find.descendant(
        of: find.byKey(const ValueKey('group-edit-gst')),
        matching: find.text('+₹ 5'),
      );
      final total = find.descendant(of: summary, matching: find.text('₹ 95'));
      final amountRight = tester.getRect(subtotal).right;
      expect(tester.getRect(discount).right, closeTo(amountRight, 1));
      expect(tester.getRect(gst).right, closeTo(amountRight, 1));
      expect(tester.getRect(total).right, closeTo(amountRight, 1));

      final calculationToggle = find.byKey(
        const ValueKey('receipt-share-breakdown-toggle'),
      );
      await tester.ensureVisible(calculationToggle);
      await tester.tap(calculationToggle);
      await tester.pumpAndSettle();
      expect(find.textContaining('Items ₹ 50'), findsNWidgets(2));
      expect(find.textContaining('Discount ₹ 5'), findsNWidgets(2));
      expect(find.textContaining('GST amount ₹ 2.50'), findsNWidgets(2));

      await _openSummaryRow(tester, 'group-edit-discount');
      await tester.enterText(
        find.byKey(const ValueKey('group-discount-amount')),
        '20',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('₹ 85'), findsWidgets);
      expect(find.textContaining('Discount ₹ 10'), findsNWidgets(2));

      await _openSummaryRow(tester, 'group-edit-discount');
      await tester.tap(find.text('Remove discount'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-add-discount')), findsOneWidget);
      expect(find.text('₹ 105'), findsWidgets);
      await _openSummaryRow(tester, 'group-edit-gst');
      await tester.enterText(find.byKey(const ValueKey('group-gst')), '0');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Enter amount'), findsOneWidget);
      await tester.tap(find.text('Remove GST'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-add-gst')), findsOneWidget);
      expect(find.text('₹ 100'), findsWidgets);
      expect(calculationToggle, findsNothing);

      await _openSummaryRow(tester, 'group-add-discount');
      await tester.tap(find.text('%').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('group-discount-percent')),
        '10',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('10%'), findsOneWidget);
      expect(find.text('₹ 90'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('saved receipt shows compact values and prefilled edit dialogs', (
    tester,
  ) async {
    final original = _billCardSplit(1);
    final result = SplitReceiptAllocation.calculate(
      original.copyWith(
        discountInput: 1000,
        checkoutPayerContactId: 1,
        checkoutPayerChosen: true,
      ),
      [
        ...original.bills!,
        SplitBillModel(
          id: 20,
          splitId: 1,
          title: 'GST',
          kind: SplitBillModel.gstKind,
          amount: 5,
          paidByUser: false,
          paidByContactId: 1,
          date: original.date,
        ),
      ],
      original.participants!,
    );
    await tester.pumpWidget(
      _localizedApp(
        AddSplitScreen(
          split: result.split.copyWith(
            bills: result.bills,
            participants: result.participants,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group-edit-discount')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-edit-gst')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-discount-amount')), findsNothing);
    expect(find.byKey(const ValueKey('group-gst')), findsNothing);
    expect(find.text('₹ 95'), findsWidgets);
    await _openSummaryRow(tester, 'group-edit-discount');
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('group-discount-amount')),
          )
          .controller!
          .text,
      '10.00',
    );
    await tester.tap(find.text('%').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await _openSummaryRow(tester, 'group-edit-discount');
    expect(find.byKey(const ValueKey('group-discount-amount')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-discount-percent')), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await _openSummaryRow(tester, 'group-edit-gst');
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('group-gst')))
          .controller!
          .text,
      '5.00',
    );
    expect(
      find.textContaining('If GST is already listed as a bill'),
      findsNothing,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('mixed item payers select checkout payer before applying', (
    tester,
  ) async {
    final original = _billCardSplit(2);
    final bills = [
      original.bills!.first.copyWith(
        paidByUser: true,
        clearPaidByContactId: true,
      ),
      original.bills!.last,
    ];
    await tester.pumpWidget(
      _localizedApp(AddSplitScreen(split: original.copyWith(bills: bills))),
    );
    await tester.pumpAndSettle();
    await _openSummaryRow(tester, 'group-add-discount');
    await tester.enterText(
      find.byKey(const ValueKey('group-discount-amount')),
      '10',
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose who paid at checkout'), findsOneWidget);
    expect(find.byKey(const ValueKey('group-add-discount')), findsOneWidget);
    final selector = find.byKey(const ValueKey('group-adjustment-payer'));
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('₹ 190'), findsWidgets);
    expect(find.byKey(const ValueKey('group-checkout-payer')), findsOneWidget);
    await _openSummaryRow(tester, 'group-checkout-payer');
    await tester.tap(find.text('Alex').last);
    await tester.pumpAndSettle();
    expect(find.text('₹ 190'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout payer change rejects an unaffordable discount', (
    tester,
  ) async {
    final original = _billCardSplit(2);
    final bills = [
      original.bills!.first.copyWith(
        paidByUser: true,
        clearPaidByContactId: true,
      ),
      original.bills!.last.copyWith(
        amount: 10,
        shares: const [
          SplitBillShareModel(contactId: null, amountPaise: 500),
          SplitBillShareModel(contactId: 1, amountPaise: 500),
        ],
      ),
    ];
    await tester.pumpWidget(
      _localizedApp(
        AddSplitScreen(
          split: original.copyWith(totalAmount: 110, bills: bills),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummaryRow(tester, 'group-add-discount');
    await tester.enterText(
      find.byKey(const ValueKey('group-discount-amount')),
      '50',
    );
    await tester.tap(find.byKey(const ValueKey('group-adjustment-payer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('₹ 60'), findsWidgets);
    await _openSummaryRow(tester, 'group-checkout-payer');
    await tester.tap(find.text('Alex').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Discount exceeds the checkout payer payment'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('₹ 60'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact rows and dialogs fit narrow screens with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _localizedApp(
        AddSplitScreen(split: _billCardSplit(1)),
        textScaler: const TextScaler.linear(1.7),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummaryRow(tester, 'group-add-discount');
    await tester.enterText(
      find.byKey(const ValueKey('group-discount-amount')),
      '10',
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    await _openSummaryRow(tester, 'group-add-gst');
    await tester.enterText(find.byKey(const ValueKey('group-gst')), '5');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group-discount-amount')), findsNothing);
    expect(find.byKey(const ValueKey('group-gst')), findsNothing);
    expect(find.byKey(const ValueKey('group-edit-discount')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-edit-gst')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adding several people keeps legacy saved shares', (
    tester,
  ) async {
    await tester.pumpWidget(
      RepositoryProvider<ContactRepository>.value(
        value: _ManyContactRepository(),
        child: _localizedApp(
          AddSplitScreen(
            split: _billCardSplit(1, legacy: true, billAmount: 120),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final existingShare = find.byKey(const ValueKey('share-1'));
    expect(tester.widget<TextFormField>(existingShare).initialValue, '60.00');

    await tester.ensureVisible(
      find.widgetWithIcon(FilledButton, Icons.person_add_rounded),
    );
    await tester.tap(
      find.widgetWithIcon(FilledButton, Icons.person_add_rounded),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sam'));
    await tester.tap(find.text('Priya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2 people'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextFormField>(existingShare).initialValue, '60.00');
    expect(find.textContaining('Sharing:'), findsNothing);
    expect(find.text('Sam'), findsWidgets);
    expect(find.text('Priya'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('batch addition skips saved contacts with the same phone', (
    tester,
  ) async {
    await tester.pumpWidget(
      RepositoryProvider<ContactRepository>.value(
        value: _DuplicateContactRepository(),
        child: _localizedApp(
          AddSplitScreen(split: _billCardSplit(1, billAmount: 120)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithIcon(FilledButton, Icons.person_add_rounded),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sam'));
    await tester.tap(find.text('Samuel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2 people'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Remove Sam'), findsOneWidget);
    expect(find.byTooltip('Remove Samuel'), findsNothing);
    expect(find.text('Sharing: You, Alex, Sam'), findsOneWidget);
    expect(find.text('This contact is already added'), findsOneWidget);
  });

  testWidgets('first bill inherits group title and later bill starts blank', (
    tester,
  ) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ContactRepository>.value(
            value: _FakeContactRepository(),
          ),
        ],
        child: BlocProvider(
          create: (_) => SplitCubit(SplitRepository()),
          child: _localizedApp(const AddSplitScreen(prefilledContactId: 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final groupTitle = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is CustomTextField && widget.labelText == 'Title *',
      ),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(groupTitle, 'Lunch');
    await tester.ensureVisible(find.text('Add Bill'));
    await tester.tap(find.text('Add Bill'));
    await tester.pumpAndSettle();

    final billName = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CustomTextField && widget.labelText == 'Bill Name *',
      ),
      matching: find.byType(TextFormField),
    );
    expect(tester.widget<TextFormField>(billName).controller?.text, 'Lunch');
    final billAmount = find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is CustomTextField && widget.labelText == 'Bill Amount *',
      ),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(billAmount, '200');
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Add Bill'));
    await tester.tap(find.text('Add Bill'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(billName).controller?.text, isEmpty);
  });

  testWidgets('bill manual sharing includes an editable You share', (
    tester,
  ) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ContactRepository>.value(
            value: _FakeContactRepository(),
          ),
        ],
        child: BlocProvider(
          create: (_) => SplitCubit(SplitRepository()),
          child: _localizedApp(const AddSplitScreen(prefilledContactId: 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Bill'));
    await tester.pumpAndSettle();
    expect(find.text('Split among'), findsOneWidget);
    expect(find.text('Sharing: You, Rahul'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is CustomTextField && widget.labelText == 'Bill Name *',
        ),
        matching: find.byType(TextFormField),
      ),
      'Drinks',
    );
    await tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is CustomTextField && widget.labelText == 'Bill Amount *',
        ),
        matching: find.byType(TextFormField),
      ),
      '100',
    );
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(find.text('You share'), findsOneWidget);
    expect(find.text('Rahul share'), findsOneWidget);

    Future<void> enterShare(String label, String amount) async {
      await tester.enterText(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget is CustomTextField && widget.labelText == label,
          ),
          matching: find.byType(TextFormField),
        ),
        amount,
      );
    }

    await enterShare('You share', '40');
    await enterShare('Rahul share', '60');
    await tester.ensureVisible(find.text('Add').last);
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.text('₹ 40'), findsOneWidget);
    expect(find.text('₹ 60'), findsOneWidget);
  });

  testWidgets('removing a sharer recalculates an equal bill', (tester) async {
    final date = DateTime(2026, 11, 2);
    final split = SplitExpenseModel(
      id: 1,
      title: 'Dinner',
      totalAmount: 90,
      paidByUser: 90,
      date: date,
      status: AppConstants.statusPending,
      allocationMode: SplitExpenseModel.perBillAllocation,
      participants: [
        SplitParticipantModel(
          splitId: 1,
          contactId: 1,
          contactName: 'Alex',
          shareAmount: 30,
          status: AppConstants.statusPending,
        ),
        SplitParticipantModel(
          splitId: 1,
          contactId: 2,
          contactName: 'Ben',
          shareAmount: 30,
          status: AppConstants.statusPending,
        ),
      ],
      bills: [
        SplitBillModel(
          id: 1,
          splitId: 1,
          title: 'Food',
          amount: 90,
          paidByUser: true,
          date: date,
          shares: const [
            SplitBillShareModel(contactId: null, amountPaise: 3000),
            SplitBillShareModel(contactId: 1, amountPaise: 3000),
            SplitBillShareModel(contactId: 2, amountPaise: 3000),
          ],
        ),
      ],
    );
    await tester.pumpWidget(_localizedApp(AddSplitScreen(split: split)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Ben'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove Ben'), findsNothing);
    expect(find.text('₹ 45'), findsNWidgets(2));
  });

  testWidgets(
    'bill card opens edit and has a separate 48-pixel remove target',
    (tester) async {
      await tester.pumpWidget(
        _localizedApp(AddSplitScreen(split: _billCardSplit(1))),
      );
      await tester.pumpAndSettle();

      final remove = find.byTooltip('Remove bill Bill 1');
      expect(tester.getSize(remove).width, 48);
      expect(tester.getSize(remove).height, 48);
      final sharing = find.text('Sharing: You, Alex');
      expect(sharing, findsOneWidget);
      expect(tester.widget<Text>(sharing).maxLines, 2);
      final amount = find.descendant(
        of: find.byKey(const ValueKey('group-bills-list')),
        matching: find.text('₹ 100'),
      );
      expect(
        tester.getTopLeft(amount).dx,
        greaterThan(tester.getTopLeft(find.text('Bill 1')).dx),
      );
      expect(
        tester.getTopLeft(find.text('Paid by: Alex')).dx,
        greaterThan(tester.getTopLeft(find.text('Bill 1')).dx),
      );
      final separator = find.descendant(
        of: find.byKey(const ValueKey('group-bills-list')),
        matching: find.text('·'),
      );
      expect(separator, findsOneWidget);
      expect(
        tester.getCenter(separator).dx,
        greaterThan(tester.getBottomRight(find.text('Bill 1')).dx),
      );
      expect(
        tester.getCenter(separator).dx,
        lessThan(tester.getTopLeft(find.text('Paid by: Alex')).dx),
      );
      expect(
        (tester.getCenter(find.text('Paid by: Alex')).dy -
                tester.getCenter(find.text('Bill 1')).dy)
            .abs(),
        lessThan(12),
      );
      expect(
        tester.getTopLeft(sharing).dy,
        greaterThan(tester.getBottomRight(amount).dy),
      );
      expect(
        tester.getTopLeft(sharing).dx,
        tester.getTopLeft(find.text('Bill 1')).dx,
      );
      expect(
        tester.getTopLeft(sharing).dy -
            tester.getBottomRight(find.text('Bill 1')).dy,
        lessThanOrEqualTo(6),
      );

      final summary = find.byKey(const ValueKey('group-share-summary'));
      final totalNotice = find.ancestor(
        of: summary,
        matching: find.byType(AppDialogNotice),
      );
      expect(totalNotice, findsOneWidget);
      expect(
        find.descendant(of: totalNotice, matching: find.text('Items subtotal')),
        findsOneWidget,
      );
      final shareAmounts = find.descendant(
        of: summary,
        matching: find.text('₹ 50'),
      );
      expect(shareAmounts, findsNWidgets(2));
      final firstCell = find.byKey(const ValueKey('group-share-cell-0'));
      final secondCell = find.byKey(const ValueKey('group-share-cell-1'));
      final divider = find.byKey(const ValueKey('group-share-column-divider'));
      expect(tester.getSize(divider).width, 1);
      expect(
        tester.getRect(divider).left,
        greaterThan(tester.getRect(firstCell).right),
      );
      expect(
        tester.getRect(divider).right,
        lessThan(tester.getRect(secondCell).left),
      );
      expect(
        tester.getTopLeft(firstCell).dy,
        closeTo(tester.getTopLeft(secondCell).dy, 1),
      );
      expect(
        tester.getTopLeft(secondCell).dx,
        greaterThan(tester.getTopLeft(firstCell).dx),
      );
      expect(
        tester.getRect(shareAmounts.at(0)).right,
        closeTo(tester.getRect(firstCell).right, 1),
      );
      expect(
        tester.getRect(shareAmounts.at(1)).right,
        closeTo(tester.getRect(secondCell).right, 1),
      );
      final you = find.descendant(of: summary, matching: find.text('You'));
      expect(tester.widget<Text>(you).style?.fontWeight, FontWeight.w800);

      await tester.ensureVisible(find.text('Bill 1'));
      await tester.tap(find.text('Bill 1'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Bill'), findsOneWidget);

      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('Edit Bill'), findsNothing);
      expect(find.text('Bill 1'), findsNothing);
      expect(find.text('No bills added'), findsOneWidget);
    },
  );

  testWidgets('five bill cards use page scrolling and leave total reachable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _localizedApp(AddSplitScreen(split: _billCardSplit(5))),
    );
    await tester.pumpAndSettle();

    final billList = tester.widget<ListView>(
      find.byKey(const ValueKey('group-bills-list')),
    );
    expect(billList.physics, isA<NeverScrollableScrollPhysics>());
    expect(
      tester.getSize(find.byKey(const ValueKey('group-bills-list'))).height,
      greaterThan(260),
    );
    expect(find.text('Bill 5'), findsOneWidget);
    await tester.ensureVisible(find.text('Items subtotal'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Items subtotal')).dy, lessThan(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('four people fit in two compact share grid rows', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _localizedApp(AddSplitScreen(split: _fourPersonBillSplit())),
    );
    await tester.pumpAndSettle();

    final cells = [
      for (var index = 0; index < 4; index++)
        find.byKey(ValueKey('group-share-cell-$index')),
    ];
    expect(tester.getTopLeft(cells[0]).dy, tester.getTopLeft(cells[1]).dy);
    expect(tester.getTopLeft(cells[2]).dy, tester.getTopLeft(cells[3]).dy);
    expect(
      tester.getTopLeft(cells[2]).dy,
      greaterThan(tester.getBottomRight(cells[0]).dy),
    );
    expect(find.text('Share Amount'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('group-share-column-divider')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('bill cards handle narrow screens and large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _localizedApp(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
          child: AddSplitScreen(
            split: _billCardSplit(1, longLabels: true, billAmount: 9999999.99),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byTooltip(
        'Remove bill A very long bill name that should remain accessible',
      ),
    );
    await tester.pumpAndSettle();
    final sharing = find.text(
      'Sharing: You, A contact with a very long name that should remain accessible',
    );
    expect(tester.widget<Text>(sharing).maxLines, 2);
    final sharingWidget = tester.widget<Text>(sharing);
    final sharingPainter = TextPainter(
      text: TextSpan(text: sharingWidget.data, style: sharingWidget.style),
      textDirection: TextDirection.ltr,
      textScaler: const TextScaler.linear(1.7),
      maxLines: sharingWidget.maxLines,
    )..layout(maxWidth: tester.getSize(sharing).width);
    final sharingLines = sharingPainter.computeLineMetrics();
    sharingPainter.dispose();
    expect(sharingLines, hasLength(2));
    expect(sharingLines.last.left, closeTo(sharingLines.first.left, 0.1));
    final title = find.text(
      'A very long bill name that should remain accessible',
    );
    final payer = find.text(
      'Paid by: A contact with a very long name that should remain accessible',
    );
    expect(
      (tester.getCenter(title).dy - tester.getCenter(payer).dy).abs(),
      lessThan(12),
    );
    expect(tester.getTopLeft(sharing).dx, tester.getTopLeft(title).dx);

    final summary = find.byKey(const ValueKey('group-share-summary'));
    expect(
      find.byKey(const ValueKey('group-share-column-divider')),
      findsNothing,
    );
    final firstCell = find.byKey(const ValueKey('group-share-cell-0'));
    final secondCell = find.byKey(const ValueKey('group-share-cell-1'));
    expect(tester.getTopLeft(firstCell).dx, tester.getTopLeft(secondCell).dx);
    expect(
      tester.getTopLeft(secondCell).dy,
      greaterThan(tester.getTopLeft(firstCell).dy),
    );
    final contactName = find.descendant(
      of: summary,
      matching: find.text(
        'A contact with a very long name that should remain accessible',
      ),
    );
    final contactAmount = find.descendant(
      of: summary,
      matching: find.text('₹ 49,99,999.99'),
    );
    expect(tester.widget<Text>(contactName).maxLines, 1);
    expect(
      tester.getTopLeft(contactAmount).dy,
      greaterThanOrEqualTo(tester.getBottomRight(contactName).dy),
    );
    expect(
      tester.getRect(contactAmount).right,
      closeTo(tester.getRect(summary).right, 1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy bill card keeps payer and omits sharer line', (
    tester,
  ) async {
    await tester.pumpWidget(
      _localizedApp(AddSplitScreen(split: _billCardSplit(1, legacy: true))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Paid by: Alex'), findsOneWidget);
    expect(find.textContaining('Sharing:'), findsNothing);
    expect(find.byKey(const ValueKey('group-share-summary')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved shared expenses use compact mode tags', (tester) async {
    final paidOnBehalf = TransactionModel(
      type: AppConstants.typeLend,
      category: AppConstants.categorySharedSpend,
      contactId: 1,
      contactName: 'Rahul',
      amount: 500,
      date: DateTime(2026, 1, 1),
      description: 'Lunch',
      sharedTotalAmount: 500,
      sharedUserShare: 0,
      sharedContactShare: 500,
      sharedPaidByUser: true,
    );

    await tester.pumpWidget(
      _localizedApp(
        TransactionListItem(transaction: paidOnBehalf, onTap: () {}),
      ),
    );

    expect(find.text('On behalf'), findsOneWidget);
    expect(find.text('Paid for Rahul'), findsOneWidget);
    expect(find.textContaining('Rahul owes you'), findsOneWidget);
    expect(find.textContaining('Rahul owes you ₹500'), findsNothing);
    expect(find.text('Expense with Someone'), findsNothing);

    final sharedCost = TransactionModel(
      type: AppConstants.typeLend,
      category: AppConstants.categorySharedSpend,
      contactId: 1,
      contactName: 'Rahul',
      amount: 500,
      date: DateTime(2026, 1, 2),
      description: 'Dinner',
      sharedTotalAmount: 1000,
      sharedUserShare: 500,
      sharedContactShare: 500,
      sharedPaidByUser: true,
    );

    await tester.pumpWidget(
      _localizedApp(TransactionListItem(transaction: sharedCost, onTap: () {})),
    );

    expect(find.text('Shared cost'), findsOneWidget);
  });

  testWidgets('home contact card separates shared expense mode counts', (
    tester,
  ) async {
    await tester.pumpWidget(
      _localizedApp(
        ContactSummaryCard(
          contactName: 'Rahul',
          transactionCount: 4,
          netBalance: 500,
          onBehalfCount: 2,
          sharedCostCount: 1,
          splitCount: 1,
          onTap: () {},
        ),
      ),
    );

    expect(find.text('On behalf 2'), findsOneWidget);
    expect(find.text('Shared cost 1'), findsOneWidget);
    expect(find.text('Expense with Someone 3'), findsNothing);
  });

  testWidgets('home contact card collapses category chips on narrow screens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _localizedApp(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: ContactSummaryCard(
              contactName: 'Rahul',
              phoneNumber: '+918600491202',
              transactionCount: 12,
              netBalance: 250000,
              cashCount: 2,
              udhariCount: 2,
              onBehalfCount: 2,
              sharedCostCount: 2,
              legacySharedSpendCount: 2,
              splitCount: 2,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('+'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('transaction card handles long shared-expense labels', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final transaction = TransactionModel(
      type: AppConstants.typeLend,
      category: AppConstants.categorySharedSpend,
      contactId: 1,
      contactName: 'Rahul with a very long display name for a narrow screen',
      contactPhone: '+918600491202',
      amount: 999999999.99,
      date: DateTime(2026, 1, 1),
      description: 'A long purchase description that must not overflow',
      sharedTotalAmount: 999999999.99,
      sharedUserShare: 0,
      sharedContactShare: 999999999.99,
      sharedPaidByUser: true,
    );

    await tester.pumpWidget(
      _localizedApp(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: TransactionListItem(transaction: transaction, onTap: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

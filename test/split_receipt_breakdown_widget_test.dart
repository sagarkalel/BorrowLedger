import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/utils/split_receipt_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_breakdown.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/screens/split_detail_screen.dart';
import 'package:borrow_ledger/presentation/widgets/split_receipt_share_breakdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReceiptRepository extends SplitRepository {
  _ReceiptRepository(this.split);

  final SplitExpenseModel split;

  @override
  Future<SplitExpenseModel?> getSplitById(int id) async => split;
}

void main() {
  testWidgets('breakdown remains readable on narrow screens with large text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
          body: SizedBox(
            width: 260,
            child: SingleChildScrollView(
              child: SplitReceiptShareBreakdown(
                rows: const [
                  SplitPersonReceiptBreakdown(
                    contactId: 1,
                    itemsPaise: 123456789,
                    discountPaise: 1234567,
                    gstPaise: 100000,
                    totalPaise: 122322222,
                  ),
                ],
                participantNames: const {1: 'A person with a very long name'},
              ),
            ),
          ),
        ),
      ),
    );
    final toggle = find.byKey(const ValueKey('receipt-share-breakdown-toggle'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Items ₹ 12,34,567.89'), findsOneWidget);
  });

  for (final settlementMode in [
    SplitExpenseModel.edgeLedgerSettlement,
    SplitExpenseModel.reviewRequiredSettlement,
    'legacy',
  ]) {
    testWidgets('saved $settlementMode receipt shows its share breakdown', (
      tester,
    ) async {
      const splitId = 1;
      final date = DateTime(2026, 12, 1);
      final calculated = SplitReceiptAllocation.calculate(
        SplitExpenseModel(
          id: splitId,
          title: 'Lunch',
          totalAmount: 0,
          paidByUser: 0,
          date: date,
          status: AppConstants.statusPending,
          allocationMode: SplitExpenseModel.perBillAllocation,
          settlementMode: settlementMode,
          discountInput: 1000,
        ),
        [
          SplitBillModel(
            splitId: splitId,
            title: 'Food',
            amount: 100,
            paidByUser: true,
            date: date,
            shares: const [
              SplitBillShareModel(contactId: null, amountPaise: 5000),
              SplitBillShareModel(contactId: 1, amountPaise: 5000),
            ],
          ),
          SplitBillModel(
            splitId: splitId,
            title: 'GST',
            kind: SplitBillModel.gstKind,
            amount: 5,
            paidByUser: true,
            date: date,
          ),
        ],
        [
          SplitParticipantModel(
            splitId: splitId,
            contactId: 1,
            shareAmount: 0,
            status: AppConstants.statusPending,
          ),
        ],
      );
      final repository = _ReceiptRepository(
        calculated.split.copyWith(
          participants: [
            calculated.participants.single.copyWith(contactName: 'Alex'),
          ],
          bills: calculated.bills,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RepositoryProvider<SplitRepository>.value(
            value: repository,
            child: const SplitDetailScreen(splitId: splitId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byKey(
        const ValueKey('receipt-share-breakdown-toggle'),
      );
      expect(toggle, findsOneWidget);
      expect(find.textContaining('Items ₹ 50'), findsNothing);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.textContaining('Items ₹ 50'), findsNWidgets(2));
      expect(find.textContaining('Discount ₹ 5'), findsNWidgets(2));
      expect(find.textContaining('GST amount ₹ 2.50'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }
}

import 'dart:async';

import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/core/services/app_lock_service.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/screens/split_detail_screen.dart';
import 'package:borrow_ledger/presentation/widgets/app_lock_gate.dart';
import 'package:borrow_ledger/presentation/widgets/settle_txn_dialog_with_partial_payment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSplitRepository extends SplitRepository {
  _FakeSplitRepository(this.split);

  SplitExpenseModel split;
  bool failNextReview = true;
  bool failNextPayment = false;
  Completer<void>? paymentGate;
  int reviewCalls = 0;
  final List<int> recordedPaymentPaise = [];
  final List<int> expectedPaymentPaise = [];
  Map<int, int>? lastBulkSnapshot;

  @override
  Future<SplitExpenseModel?> getSplitById(int id) async => split;

  @override
  Future<List<SplitReviewEffect>> getReviewEffects(int splitId) async =>
      const [];

  @override
  Future<void> completeSettlementReview(
    int splitId, {
    required Map<int, int> effectRouteOrders,
    required Map<int, int> manualPaidByRouteOrder,
    required String note,
    required bool acknowledgeBalanceCorrection,
  }) async {
    reviewCalls++;
    if (failNextReview) {
      failNextReview = false;
      throw StateError('This expense is no longer awaiting review.');
    }

    split = split.copyWith(
      settlementMode: SplitExpenseModel.edgeLedgerSettlement,
      obligations: [
        SplitObligationModel(
          id: 1,
          splitId: splitId,
          fromParticipantId: null,
          toParticipantId: 11,
          amountPaise: 10000,
        ),
      ],
    );
  }

  @override
  Future<void> recordObligationPayment(
    int obligationId,
    int amountPaise, {
    int? expectedRemainingPaise,
  }) async {
    if (failNextPayment) {
      failNextPayment = false;
      throw StateError('Temporary payment write failure.');
    }
    final obligations = [...?split.obligations];
    final index = obligations.indexWhere((item) => item.id == obligationId);
    if (index < 0) throw StateError('Obligation no longer exists.');
    final obligation = obligations[index];
    if (expectedRemainingPaise != null &&
        obligation.remainingPaise != expectedRemainingPaise) {
      throw StateError('The payment changed. Review the remaining amount.');
    }
    final gate = paymentGate;
    if (gate != null) {
      await gate.future;
      paymentGate = null;
    }
    recordedPaymentPaise.add(amountPaise);
    expectedPaymentPaise.add(expectedRemainingPaise ?? -1);
    obligations[index] = obligation.copyWith(
      paidPaise: obligation.paidPaise + amountPaise,
    );
    final fullySettled = obligations.every((item) => item.remainingPaise == 0);
    split = split.copyWith(
      obligations: obligations,
      status: fullySettled
          ? AppConstants.statusSettled
          : AppConstants.statusPending,
    );
  }

  @override
  Future<void> settleSplit(
    int splitId, {
    Map<int, int>? expectedRemainingPaiseByObligation,
  }) async {
    lastBulkSnapshot = expectedRemainingPaiseByObligation;
    final obligations = [...?split.obligations];
    if (expectedRemainingPaiseByObligation != null) {
      final current = {
        for (final item in obligations)
          if (item.remainingPaise > 0) item.id!: item.remainingPaise,
      };
      if (current.length != expectedRemainingPaiseByObligation.length ||
          expectedRemainingPaiseByObligation.entries.any(
            (entry) => current[entry.key] != entry.value,
          )) {
        throw StateError('The remaining transfers changed.');
      }
    }
    split = split.copyWith(
      obligations: obligations
          .map((item) => item.copyWith(paidPaise: item.amountPaise))
          .toList(),
      status: AppConstants.statusSettled,
    );
  }
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  final visibleText = tester
      .widgetList<Text>(find.byType(Text))
      .map((widget) => widget.data)
      .whereType<String>()
      .join(' | ');
  fail('Timed out waiting for $finder. Visible text: $visibleText');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeSplitRepository repository;
  late AppLockService appLockService;
  const splitId = 1;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appLockService = AppLockService(
      preferencesLoader: SharedPreferences.getInstance,
    );
    await appLockService.initialize();

    repository = _FakeSplitRepository(
      SplitExpenseModel(
        id: splitId,
        title: 'Lunch',
        totalAmount: 200,
        paidByUser: 0,
        date: DateTime(2026, 11, 19),
        status: AppConstants.statusPending,
        settlementMode: SplitExpenseModel.reviewRequiredSettlement,
        participants: [
          SplitParticipantModel(
            id: 11,
            splitId: splitId,
            contactId: 7,
            contactName: 'Aadarsh',
            shareAmount: 100,
            expensePaid: 200,
            status: AppConstants.statusPending,
          ),
        ],
      ),
    );
  });

  Widget buildApp({TextScaler? textScaler}) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => textScaler == null
          ? child!
          : MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: textScaler),
              child: child!,
            ),
      home: RepositoryProvider<SplitRepository>.value(
        value: repository,
        child: AppLockGate(
          service: appLockService,
          child: const SplitDetailScreen(splitId: splitId),
        ),
      ),
    );
  }

  SplitExpenseModel singleRouteSplit({
    String contactName = 'Aadarsh',
    int paidPaise = 0,
  }) {
    return SplitExpenseModel(
      id: splitId,
      title: 'Lunch',
      totalAmount: 200,
      paidByUser: 0,
      date: DateTime(2026, 11, 19),
      status: AppConstants.statusPending,
      settlementMode: SplitExpenseModel.edgeLedgerSettlement,
      bills: [
        SplitBillModel(
          splitId: splitId,
          title: 'Lunch',
          amount: 200,
          paidByUser: true,
          date: DateTime(2026, 11, 19),
        ),
      ],
      participants: [
        SplitParticipantModel(
          id: 11,
          splitId: splitId,
          contactId: 7,
          contactName: contactName,
          shareAmount: 100,
          expensePaid: 200,
          status: AppConstants.statusPending,
        ),
      ],
      obligations: [
        SplitObligationModel(
          id: 21,
          splitId: splitId,
          fromParticipantId: null,
          toParticipantId: 11,
          amountPaise: 10000,
          paidPaise: paidPaise,
        ),
      ],
    );
  }

  testWidgets('contact settle dialog retains full and partial actions', (
    tester,
  ) async {
    double? partialAmount;
    var fullSettleCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SettleDialog(
              netBalance: 100,
              isPositive: false,
              isDark: false,
              onFullSettle: () => fullSettleCount++,
              onPartialSettle: (amount) => partialAmount = amount,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Full Settlement'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.text('Partial'));
    await tester.pumpAndSettle();
    final amountField = find.byType(TextFormField);
    expect(amountField, findsOneWidget);
    await tester.enterText(amountField, '25.50');
    await tester.ensureVisible(find.text('Settle Partial'));
    await tester.tap(find.text('Settle Partial'));
    await tester.pumpAndSettle();
    expect(partialAmount, 25.5);
    expect(fullSettleCount, 0);

    await tester.tap(find.text('Full Settlement'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    await tester.ensureVisible(find.text('Settle Full'));
    await tester.tap(find.text('Settle Full'));
    await tester.pumpAndSettle();
    expect(fullSettleCount, 1);
    expect(partialAmount, 25.5);
    expect(tester.takeException(), isNull);
  });

  Future<void> openReviewDialog(WidgetTester tester) async {
    await tester.pumpWidget(buildApp());
    await _pumpUntilFound(tester, find.text('Review recorded payments'));
    await tester.tap(find.text('Review recorded payments'));
    await _pumpUntilFound(tester, find.text('Review group payments'));
    expect(find.text('Review group payments'), findsOneWidget);
  }

  testWidgets('closing review dialog does not use disposed controllers', (
    tester,
  ) async {
    await openReviewDialog(tester);
    final noteField = find.byType(TextField).last;
    await tester.ensureVisible(noteField);
    await tester.enterText(noteField, 'Checked the payment record');
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Review group payments'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('save errors stay in the dialog and can be retried', (
    tester,
  ) async {
    await openReviewDialog(tester);
    final noteField = find.byType(TextField).last;
    await tester.ensureVisible(noteField);
    await tester.enterText(noteField, 'Checked the payment record');

    await tester.tap(find.text('Complete review'));
    await _pumpUntilFound(
      tester,
      find.text('This expense is no longer awaiting review.'),
    );

    expect(
      find.text('This expense is no longer awaiting review.'),
      findsOneWidget,
    );
    expect(find.text('Review group payments'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'Checked the payment record',
    );

    await tester.tap(find.text('Complete review'));
    await _pumpUntilFound(tester, find.text('Who pays whom'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(repository.reviewCalls, 2);
    expect(find.text('Review group payments'), findsNothing);
    expect(find.text('Who pays whom'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('route settlement uses one full/partial dialog', (tester) async {
    repository.split = SplitExpenseModel(
      id: splitId,
      title: 'Lunch',
      totalAmount: 200,
      paidByUser: 0,
      date: DateTime(2026, 11, 19),
      status: AppConstants.statusPending,
      settlementMode: SplitExpenseModel.edgeLedgerSettlement,
      participants: [
        SplitParticipantModel(
          id: 11,
          splitId: splitId,
          contactId: 7,
          contactName: 'Aadarsh',
          shareAmount: 100,
          expensePaid: 200,
          status: AppConstants.statusPending,
        ),
      ],
      obligations: [
        SplitObligationModel(
          id: 21,
          splitId: splitId,
          fromParticipantId: null,
          toParticipantId: 11,
          amountPaise: 10000,
        ),
      ],
    );
    await tester.pumpWidget(buildApp());
    await _pumpUntilFound(tester, find.widgetWithText(TextButton, 'Settle'));

    expect(find.widgetWithText(TextButton, 'Settle'), findsOneWidget);
    expect(find.text('Record partial payment'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Settle all remaining transfers'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Settle all remaining transfers'), findsWidgets);
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Settle'));
    final routeLabel = find.text('You → Aadarsh');
    final settleAction = find.widgetWithText(TextButton, 'Settle');
    expect(tester.widget<Text>(routeLabel).maxLines, 1);
    expect(
      tester.getCenter(routeLabel).dy,
      closeTo(tester.getCenter(settleAction).dy, 8),
    );
    final dueSummary = find.text('Remaining: ₹ 100');
    expect(dueSummary, findsOneWidget);
    expect(
      find.ancestor(of: dueSummary, matching: find.byType(TextButton)),
      findsNothing,
    );
    await tester.tap(dueSummary);
    await tester.pump();
    expect(find.text('Full Settlement'), findsNothing);

    await tester.tap(settleAction);
    await _pumpUntilFound(tester, find.text('Full Settlement'));
    expect(find.text('Full Settlement'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(
      find.text('Record ₹ 100 as paid in full for this transfer?'),
      findsOneWidget,
    );

    await tester.tap(find.text('Partial'));
    await tester.pumpAndSettle();
    final partialAmount = find.byType(TextField).last;
    expect(tester.widget<TextField>(partialAmount).controller!.text, isEmpty);
    await tester.enterText(partialAmount, '25.55');
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();

    expect(repository.recordedPaymentPaise, [2555]);
    expect(repository.expectedPaymentPaise, [10000]);
    expect(find.text('Remaining: ₹ 100'), findsNothing);
    expect(find.text('Paid: ₹ 25.55 • Remaining: ₹ 74.45'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Payment history'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Settle'));
    await _pumpUntilFound(tester, find.text('Full Settlement'));
    expect(find.text('Full Settlement'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(
      find.text('Record ₹ 74.45 as paid in full for this transfer?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Settle ₹ 74.45'));
    await tester.pumpAndSettle();

    expect(repository.recordedPaymentPaise, [2555, 7445]);
    expect(repository.expectedPaymentPaise, [10000, 7445]);
    expect(find.text('SETTLED • Paid: ₹ 100'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Settle'), findsNothing);
    final routeCard = find
        .ancestor(of: routeLabel, matching: find.byType(Card))
        .first;
    final settledIcon = find.descendant(
      of: routeCard,
      matching: find.byIcon(Icons.check_circle),
    );
    expect(
      tester.getCenter(routeLabel).dy,
      closeTo(tester.getCenter(settledIcon).dy, 10),
    );
    expect(find.text('Settle all remaining transfers'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inline route action handles a long name on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    repository.split = singleRouteSplit(
      contactName: 'Aadarsh With an Extremely Long Participant Name',
      paidPaise: 2500,
    );

    await tester.pumpWidget(buildApp());
    await _pumpUntilFound(tester, find.text('Lunch'));
    final settleAction = find.widgetWithText(TextButton, 'Settle');
    await tester.scrollUntilVisible(
      find.text('Who pays whom'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilFound(tester, settleAction);
    await tester.scrollUntilVisible(
      find.text('Settle all remaining transfers'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(settleAction);

    final routeLabel = find.text(
      'You → Aadarsh With an Extremely Long Participant Name',
    );
    final historyAction = find.widgetWithText(TextButton, 'Payment history');
    expect(tester.widget<Text>(routeLabel).maxLines, 1);
    expect(find.text('Paid: ₹ 25 • Remaining: ₹ 75'), findsOneWidget);
    expect(
      tester.getCenter(routeLabel).dy,
      closeTo(tester.getCenter(settleAction).dy, 10),
    );
    expect(tester.getSize(settleAction).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(historyAction).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('inline route action remains usable with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    repository.split = singleRouteSplit(
      contactName: 'Aadarsh With an Extremely Long Participant Name',
      paidPaise: 2500,
    );

    await tester.pumpWidget(buildApp(textScaler: TextScaler.linear(1.4)));
    await _pumpUntilFound(tester, find.text('Lunch'));
    await tester.scrollUntilVisible(
      find.text('Who pays whom'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final settleAction = find.widgetWithText(TextButton, 'Settle');
    await _pumpUntilFound(tester, settleAction);
    await tester.ensureVisible(settleAction);
    final routeLabel = find.text(
      'You → Aadarsh With an Extremely Long Participant Name',
    );
    expect(
      tester.getCenter(routeLabel).dy,
      closeTo(tester.getCenter(settleAction).dy, 10),
    );
    expect(find.text('Paid: ₹ 25 • Remaining: ₹ 75'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'route partial amount validation and write errors keep dialog open',
    (tester) async {
      repository.split = SplitExpenseModel(
        id: splitId,
        title: 'Lunch',
        totalAmount: 200,
        paidByUser: 0,
        date: DateTime(2026, 11, 19),
        status: AppConstants.statusPending,
        settlementMode: SplitExpenseModel.edgeLedgerSettlement,
        participants: [
          SplitParticipantModel(
            id: 11,
            splitId: splitId,
            contactId: 7,
            contactName: 'Aadarsh',
            shareAmount: 100,
            expensePaid: 200,
            status: AppConstants.statusPending,
          ),
        ],
        obligations: [
          SplitObligationModel(
            id: 21,
            splitId: splitId,
            fromParticipantId: null,
            toParticipantId: 11,
            amountPaise: 10000,
          ),
        ],
      );
      repository.failNextPayment = true;
      await tester.pumpWidget(buildApp());
      await _pumpUntilFound(tester, find.widgetWithText(TextButton, 'Settle'));
      await tester.scrollUntilVisible(
        find.text('Settle all remaining transfers'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.widgetWithText(TextButton, 'Settle'));
      await tester.tap(find.widgetWithText(TextButton, 'Settle'));
      await _pumpUntilFound(tester, find.text('Full Settlement'));
      await tester.tap(find.text('Partial'));
      await tester.pumpAndSettle();

      final amountField = find.byType(TextField).last;
      await tester.enterText(amountField, '0');
      await tester.tap(find.text('Record payment'));
      await _pumpUntilFound(
        tester,
        find.text(
          'Enter an amount greater than zero and no greater than the remaining amount.',
        ),
      );
      expect(find.widgetWithText(TextButton, 'Settle'), findsOneWidget);
      expect(repository.recordedPaymentPaise, isEmpty);

      await tester.enterText(amountField, '10.00');
      await tester.tap(find.text('Record payment'));
      await _pumpUntilFound(
        tester,
        find.text('Temporary payment write failure.'),
      );
      expect(find.widgetWithText(TextButton, 'Settle'), findsOneWidget);
      expect(tester.widget<TextField>(amountField).controller!.text, '10.00');
      expect(repository.recordedPaymentPaise, isEmpty);

      await tester.tap(find.text('Record payment'));
      await tester.pumpAndSettle();
      expect(repository.recordedPaymentPaise, [1000]);
      expect(repository.expectedPaymentPaise, [10000]);
      expect(find.text('Remaining: ₹ 100'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('route payment rejects stale amounts and blocks double submit', (
    tester,
  ) async {
    repository.split = SplitExpenseModel(
      id: splitId,
      title: 'Lunch',
      totalAmount: 200,
      paidByUser: 0,
      date: DateTime(2026, 11, 19),
      status: AppConstants.statusPending,
      settlementMode: SplitExpenseModel.edgeLedgerSettlement,
      participants: [
        SplitParticipantModel(
          id: 11,
          splitId: splitId,
          contactId: 7,
          contactName: 'Aadarsh',
          shareAmount: 100,
          expensePaid: 200,
          status: AppConstants.statusPending,
        ),
      ],
      obligations: [
        SplitObligationModel(
          id: 21,
          splitId: splitId,
          fromParticipantId: null,
          toParticipantId: 11,
          amountPaise: 10000,
        ),
      ],
    );
    await tester.pumpWidget(buildApp());
    await _pumpUntilFound(tester, find.widgetWithText(TextButton, 'Settle'));
    await tester.scrollUntilVisible(
      find.text('Settle all remaining transfers'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Settle'));
    await tester.tap(find.widgetWithText(TextButton, 'Settle'));
    await _pumpUntilFound(tester, find.text('Full Settlement'));
    await tester.tap(find.text('Partial'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '25.00');

    final originalObligation = repository.split.obligations!.single;
    repository.split = repository.split.copyWith(
      obligations: [originalObligation.copyWith(paidPaise: 1000)],
    );
    await tester.tap(find.text('Record payment'));
    await _pumpUntilFound(
      tester,
      find.text(
        'The remaining transfers changed. Refresh the expense and review them again.',
      ),
    );
    expect(repository.recordedPaymentPaise, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      '25.00',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    repository.split = repository.split.copyWith(
      obligations: [originalObligation.copyWith(paidPaise: 0)],
      status: AppConstants.statusPending,
    );
    repository.paymentGate = Completer<void>();
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Settle'));
    await tester.tap(find.widgetWithText(TextButton, 'Settle'));
    await _pumpUntilFound(tester, find.text('Full Settlement'));
    final submitButton = find.widgetWithText(FilledButton, 'Settle ₹ 100');
    final dialogSubmitButton = find.descendant(
      of: find.byType(AlertDialog).last,
      matching: find.byType(FilledButton),
    );
    await tester.tap(submitButton);
    await tester.pump();
    expect(tester.widget<FilledButton>(dialogSubmitButton).onPressed, isNull);
    expect(repository.recordedPaymentPaise, isEmpty);

    repository.paymentGate!.complete();
    await tester.pumpAndSettle();
    expect(repository.recordedPaymentPaise, [10000]);
    expect(repository.expectedPaymentPaise, [10000]);
    expect(find.text('SETTLED • Paid: ₹ 100'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale group confirmation reports changed balances without saving', (
    tester,
  ) async {
    repository.split = SplitExpenseModel(
      id: splitId,
      title: 'Lunch',
      totalAmount: 200,
      paidByUser: 0,
      date: DateTime(2026, 11, 19),
      status: AppConstants.statusPending,
      settlementMode: SplitExpenseModel.edgeLedgerSettlement,
      participants: [
        SplitParticipantModel(
          id: 11,
          splitId: splitId,
          contactId: 7,
          contactName: 'Aadarsh',
          shareAmount: 100,
          expensePaid: 200,
          status: AppConstants.statusPending,
        ),
      ],
      obligations: [
        SplitObligationModel(
          id: 21,
          splitId: splitId,
          fromParticipantId: null,
          toParticipantId: 11,
          amountPaise: 10000,
        ),
      ],
    );
    await tester.pumpWidget(buildApp());
    await _pumpUntilFound(tester, find.text('Who pays whom'));
    await tester.scrollUntilVisible(
      find.text('Settle all remaining transfers'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Settle all remaining transfers'));
    await _pumpUntilFound(
      tester,
      find.text(
        'This records every listed transfer as paid. Confirm only if each transfer has actually been settled.',
      ),
    );

    repository.split = repository.split.copyWith(
      obligations: [
        repository.split.obligations!.single.copyWith(paidPaise: 2500),
      ],
    );
    await tester.tap(find.text('Confirm'));
    await _pumpUntilFound(
      tester,
      find.text(
        'The remaining transfers changed. Refresh the expense and review them again.',
      ),
    );

    expect(repository.lastBulkSnapshot, {21: 10000});
    expect(repository.split.obligations!.single.paidPaise, 2500);
    expect(find.text('Settle all remaining transfers'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

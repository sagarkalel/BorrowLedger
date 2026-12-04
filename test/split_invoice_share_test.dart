import 'dart:io';

import 'package:borrow_ledger/core/constants/app_constants.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/models/user_profile_model.dart';
import 'package:borrow_ledger/data/repositories/split_repository.dart';
import 'package:borrow_ledger/data/repositories/user_profile_repository.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/screens/split_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

class _SplitRepository extends SplitRepository {
  _SplitRepository(this.split);
  final SplitExpenseModel split;

  @override
  Future<SplitExpenseModel?> getSplitById(int id) async => split;
}

class _ProfileRepository extends UserProfileRepository {
  @override
  Future<UserProfileModel> getProfile() async =>
      const UserProfileModel(name: 'You', phone: '9876543210');
}

class _ShareCapture extends SharePlatform {
  ShareParams? params;

  @override
  Future<ShareResult> share(ShareParams params) async {
    this.params = params;
    return ShareResult.unavailable;
  }
}

SplitExpenseModel _splitWithPeople(
  int people, {
  bool edgeLedger = false,
  bool missingShares = false,
  bool differentBillDate = false,
  String receiptMode = 'both',
  bool longText = false,
}) {
  final date = DateTime(2026, 12, 2);
  final adjustedReceipt = people == 1;
  final hasDiscount = adjustedReceipt && receiptMode != 'gst';
  final hasGst = adjustedReceipt && receiptMode != 'discount';
  final participantShare = adjustedReceipt
      ? 50.0 - (hasDiscount ? 5 : 0) + (hasGst ? 2.5 : 0)
      : 1.0;
  final ownerItemShare = adjustedReceipt ? 50.0 : 100.0 - people;
  return SplitExpenseModel(
    id: 1,
    title: 'Lunch / दोपहर का भोजन',
    description: 'A group lunch with a long receipt description',
    totalAmount: adjustedReceipt
        ? 100 - (hasDiscount ? 10 : 0) + (hasGst ? 5 : 0)
        : 100,
    paidByUser: adjustedReceipt
        ? 100 - (hasDiscount ? 10 : 0) + (hasGst ? 5 : 0)
        : 100,
    date: date,
    status: AppConstants.statusPending,
    settlementMode: edgeLedger
        ? SplitExpenseModel.edgeLedgerSettlement
        : SplitExpenseModel.legacyAllocation,
    allocationMode: adjustedReceipt
        ? SplitExpenseModel.perBillAllocation
        : SplitExpenseModel.legacyAllocation,
    discountMode: SplitExpenseModel.discountPercent,
    discountInput: hasDiscount ? 1000 : 0,
    discountAmountPaise: hasDiscount ? 1000 : 0,
    participants: [
      for (var index = 0; index < people; index++)
        SplitParticipantModel(
          id: index + 1,
          splitId: 1,
          contactId: index + 1,
          contactName: longText
              ? 'Person ${index + 1} with a long multilingual name राम कृष्ण गणेश कुलकर्णी'
              : 'Person ${index + 1}',
          shareAmount: participantShare,
          status: AppConstants.statusPending,
        ),
    ],
    bills: [
      SplitBillModel(
        id: 1,
        splitId: 1,
        title: 'Food',
        note: longText
            ? 'Shared lunch bill with a longer description that wraps across several lines in the bill column'
            : 'Shared lunch bill',
        amount: 100,
        paidByUser: true,
        date: differentBillDate ? DateTime(2025, 1, 1) : date,
        shares: missingShares
            ? const []
            : [
                SplitBillShareModel(
                  contactId: null,
                  amountPaise: (ownerItemShare * 100).round(),
                ),
                for (var index = 0; index < people; index++)
                  SplitBillShareModel(
                    contactId: index + 1,
                    amountPaise: adjustedReceipt ? 5000 : 100,
                  ),
              ],
      ),
      if (hasGst)
        SplitBillModel(
          id: 2,
          splitId: 1,
          title: 'GST',
          kind: SplitBillModel.gstKind,
          amount: 5,
          paidByUser: true,
          date: date,
          shares: const [
            SplitBillShareModel(contactId: null, amountPaise: 250),
            SplitBillShareModel(contactId: 1, amountPaise: 250),
          ],
        ),
    ],
    obligations: edgeLedger
        ? const [
            SplitObligationModel(
              id: 1,
              splitId: 1,
              fromParticipantId: 1,
              toParticipantId: null,
              amountPaise: 4750,
            ),
          ]
        : const [],
  );
}

SplitExpenseModel _multiPayerSplit({
  bool mediator = false,
  bool partiallyPaid = false,
  bool settled = false,
  bool reviewRequired = false,
}) {
  final date = DateTime(2026, 12, 2);
  final firstAmount = mediator ? 2500 : 1000;
  final secondAmount = mediator ? 1000 : 1500;
  return SplitExpenseModel(
    id: 2,
    title: 'Shared dinner',
    totalAmount: 100,
    paidByUser: 60,
    date: date,
    status: settled ? AppConstants.statusSettled : AppConstants.statusPending,
    settlementMode: reviewRequired
        ? SplitExpenseModel.reviewRequiredSettlement
        : SplitExpenseModel.edgeLedgerSettlement,
    allocationMode: SplitExpenseModel.perBillAllocation,
    settlementRouteMode: mediator
        ? AppConstants.splitRouteMediator
        : 'optimized',
    settlementMediatorContactId: mediator ? 1 : null,
    participants: [
      SplitParticipantModel(
        id: 1,
        splitId: 2,
        contactId: 1,
        contactName: 'Person 1',
        shareAmount: 25,
        expensePaid: 40,
        status: AppConstants.statusPending,
      ),
      SplitParticipantModel(
        id: 2,
        splitId: 2,
        contactId: 2,
        contactName: 'Person 2',
        shareAmount: 25,
        status: AppConstants.statusPending,
      ),
    ],
    bills: [
      SplitBillModel(
        splitId: 2,
        title: 'Food',
        amount: 60,
        paidByUser: true,
        date: date,
        shares: const [
          SplitBillShareModel(contactId: null, amountPaise: 3000),
          SplitBillShareModel(contactId: 1, amountPaise: 1500),
          SplitBillShareModel(contactId: 2, amountPaise: 1500),
        ],
      ),
      SplitBillModel(
        splitId: 2,
        title: 'Drinks',
        amount: 40,
        paidByUser: false,
        paidByContactId: 1,
        paidByContactName: 'Person 1',
        date: date,
        shares: const [
          SplitBillShareModel(contactId: null, amountPaise: 2000),
          SplitBillShareModel(contactId: 1, amountPaise: 1000),
          SplitBillShareModel(contactId: 2, amountPaise: 1000),
        ],
      ),
    ],
    obligations: reviewRequired
        ? const []
        : [
            SplitObligationModel(
              id: 1,
              splitId: 2,
              fromParticipantId: 2,
              toParticipantId: mediator ? 1 : null,
              amountPaise: firstAmount,
              paidPaise: settled
                  ? firstAmount
                  : partiallyPaid
                  ? 500
                  : 0,
            ),
            SplitObligationModel(
              id: 2,
              splitId: 2,
              fromParticipantId: mediator ? 1 : 2,
              toParticipantId: mediator ? null : 1,
              amountPaise: secondAmount,
              paidPaise: settled ? secondAmount : 0,
            ),
          ],
  );
}

SplitExpenseModel _inconsistentReceipt() {
  final original = _splitWithPeople(1);
  return original.copyWith(
    bills: [original.bills!.first, original.bills!.last.copyWith(amount: 6)],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pathChannel = const MethodChannel('plugins.flutter.io/path_provider');
  final share = _ShareCapture();
  final previousSharePlatform = SharePlatform.instance;
  setUpAll(() async {
    SharePlatform.instance = share;
    await (FontLoader(
      'ExportLatin',
    )..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))).load();
    await (FontLoader('ExportDevanagari')..addFont(
          rootBundle.load('assets/fonts/NotoSansDevanagari-Regular.ttf'),
        ))
        .load();
  });
  tearDownAll(() => SharePlatform.instance = previousSharePlatform);

  for (final (
        people,
        language,
        edgeLedger,
        missingShares,
        differentBillDate,
        receiptMode,
        longText,
      )
      in [
        (1, 'en', false, false, false, 'both', false),
        (1, 'hi', true, false, false, 'both', false),
        (1, 'mr', false, false, false, 'both', false),
        (45, 'en', false, false, false, 'both', false),
        (1, 'en', false, true, false, 'both', false),
        (1, 'en', false, false, true, 'both', false),
        (1, 'en', false, false, false, 'discount', false),
        (1, 'en', false, false, false, 'gst', false),
        (1, 'mr', false, false, false, 'both', true),
      ]) {
    testWidgets(
      'sharing a $people-person $language split with $receiptMode adjustments, missing shares $missingShares, distinct date $differentBillDate, long text $longText',
      (tester) async {
        final directory = Directory.systemTemp.createTempSync('split_share_');
        share.params = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, (_) async => directory.path);
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(pathChannel, null);
          directory.deleteSync(recursive: true);
        });

        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MultiRepositoryProvider(
              providers: [
                RepositoryProvider<SplitRepository>.value(
                  value: _SplitRepository(
                    _splitWithPeople(
                      people,
                      edgeLedger: edgeLedger,
                      missingShares: missingShares,
                      differentBillDate: differentBillDate,
                      receiptMode: receiptMode,
                      longText: longText,
                    ),
                  ),
                ),
                RepositoryProvider<UserProfileRepository>.value(
                  value: _ProfileRepository(),
                ),
              ],
              child: const SplitDetailScreen(splitId: 1),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (language == 'en') {
          expect(find.text('02 Dec 2026'), findsOneWidget);
          expect(
            find.text('01 Jan 2025'),
            differentBillDate ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('Share details not recorded'),
            missingShares ? findsOneWidget : findsNothing,
          );
          expect(find.textContaining('12:00 AM'), findsNothing);
        }
        await tester.tap(find.byIcon(Icons.share_rounded));
        await tester.pump();
        await tester.runAsync(() async {
          for (
            var attempt = 0;
            attempt < 100 && share.params == null;
            attempt++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await tester.pump();
        expect(tester.takeException(), isNull);
        final files = share.params?.files;
        expect(files, isNotNull);
        expect(files, hasLength(1));
        expect(files!.single.path, endsWith(people == 1 ? '.png' : '.pdf'));
        expect(File(files.single.path).lengthSync(), greaterThan(1000));
        final bytes = File(files.single.path).readAsBytesSync();
        if (people == 1) {
          expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        } else {
          expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        }
      },
    );
  }

  for (final (name, split) in [
    ('multiple_payers', _multiPayerSplit()),
    ('edge_partial', _multiPayerSplit(partiallyPaid: true)),
    ('edge_settled', _multiPayerSplit(settled: true)),
    ('mediator', _multiPayerSplit(mediator: true)),
    ('review_required', _multiPayerSplit(reviewRequired: true)),
    ('inconsistent_receipt', _inconsistentReceipt()),
    (
      'legacy_partial',
      _splitWithPeople(1).copyWith(
        participants: [
          _splitWithPeople(1).participants!.single.copyWith(paid: 20),
        ],
      ),
    ),
  ]) {
    testWidgets('sharing $name', (tester) async {
      final directory = Directory.systemTemp.createTempSync('split_share_');
      share.params = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (_) async => directory.path);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, null);
        directory.deleteSync(recursive: true);
      });
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<SplitRepository>.value(
                value: _SplitRepository(split),
              ),
              RepositoryProvider<UserProfileRepository>.value(
                value: _ProfileRepository(),
              ),
            ],
            child: const SplitDetailScreen(splitId: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.share_rounded));
      await tester.pump();
      if (name == 'review_required') {
        await tester.pumpAndSettle();
        expect(share.params, isNull);
        expect(
          find.textContaining('needs settlement review before an invoice'),
          findsOneWidget,
        );
        return;
      }
      await tester.runAsync(() async {
        for (
          var attempt = 0;
          attempt < 100 && share.params == null;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
      final file = share.params?.files?.single;
      expect(file, isNotNull);
      final bytes = File(file!.path).readAsBytesSync();
      expect(bytes.length, greaterThan(1000));
      final pdf = file.path.endsWith('.pdf');
      if (pdf) {
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      } else {
        expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      }
    });
  }
}

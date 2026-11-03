import 'package:borrow_ledger/data/models/contact_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/widgets/group_payment_coverage_summary.dart';
import 'package:borrow_ledger/presentation/widgets/person_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _contacts = [
  ContactModel(id: 1, name: 'Rahul'),
  ContactModel(id: 2, name: 'Alex'),
  ContactModel(id: 3, name: 'Sam'),
];

Widget _app(Widget home, {double textScale = 1, double keyboardInset = 0}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: keyboardInset),
        ),
        child: child!,
      ),
      home: Scaffold(body: home),
    );

void main() {
  testWidgets(
    'group picker marks existing people and keeps selections during search',
    (tester) async {
      GroupParticipantPickerResult? result;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showGroupParticipantPickerSheet(
                  context: context,
                  contacts: _contacts,
                  addedContactIds: {1},
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('Add 0 people'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Rahul, Added' &&
              widget.properties.enabled == false,
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Rahul'));
      await tester.tap(find.text('Alex'));
      await tester.pumpAndSettle();
      expect(find.text('Add 1 person'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Alex' &&
              widget.properties.selected == true,
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextFormField), 'Sam');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sam').last);
      await tester.pumpAndSettle();
      expect(find.text('Add 2 people'), findsOneWidget);

      await tester.tap(find.text('Phone Contacts'));
      await tester.pumpAndSettle();
      expect(
        find.text('Add or clear selected people before switching sources.'),
        findsOneWidget,
      );
      expect(find.text('Add 2 people'), findsOneWidget);

      await tester.tap(find.text('Add 2 people'));
      await tester.pumpAndSettle();
      expect(result?.isSavedPeopleBatch, isTrue);
      expect(result?.contacts.map((contact) => contact.id).toList(), [2, 3]);
    },
  );

  testWidgets(
    'group picker cancellation discards choices and manual stays single',
    (tester) async {
      GroupParticipantPickerResult? result;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showGroupParticipantPickerSheet(
                  context: context,
                  contacts: _contacts,
                  addedContactIds: {},
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alex'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(result, isNull);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alex'));
      await tester.tap(find.text('Manual Entry'));
      await tester.pumpAndSettle();
      expect(find.text('Clear selection'), findsOneWidget);
      await tester.tap(find.text('Clear selection'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manual Entry'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Taylor');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(result?.isSavedPeopleBatch, isFalse);
      expect(result?.contacts.single.name, 'Taylor');
    },
  );

  testWidgets('ordinary person picker still returns one contact on tap', (
    tester,
  ) async {
    PersonPickerResult? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showPersonPickerSheet(
                context: context,
                contacts: _contacts,
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Add 0 people'), findsNothing);
    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(result?.contact.id, 2);
  });

  testWidgets('group picker footer fits a narrow screen with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showGroupParticipantPickerSheet(
              context: context,
              contacts: _contacts,
              addedContactIds: {},
            ),
            child: const Text('Open'),
          ),
        ),
        textScale: 1.8,
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(find.text('Add 1 person'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('group picker remains usable above the keyboard', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showGroupParticipantPickerSheet(
              context: context,
              contacts: _contacts,
              addedContactIds: {},
            ),
            child: const Text('Open'),
          ),
        ),
        textScale: 1.8,
        keyboardInset: 240,
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Add 0 people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paid summary is compact and only flags mismatched totals', (
    tester,
  ) async {
    Future<void> show(double total, double you, double others) async {
      await tester.pumpWidget(
        _app(
          GroupPaymentCoverageSummary(
            totalAmount: total,
            paidByUser: you,
            paidByOthers: others,
          ),
        ),
      );
    }

    await show(100, 60, 40);
    expect(find.text('Paid by:'), findsOneWidget);
    expect(find.text('You ₹ 60'), findsOneWidget);
    expect(find.text('Others ₹ 40'), findsOneWidget);
    expect(find.text('Ready'), findsNothing);
    expect(find.textContaining('Paid total:'), findsNothing);

    await show(0, 0, 0);
    expect(find.textContaining('Left'), findsNothing);
    expect(find.textContaining('Over by'), findsNothing);

    await show(100, 40, 40);
    expect(find.text('Left ₹ 20'), findsOneWidget);

    await show(100, 80, 40);
    expect(find.text('Over by ₹ 20'), findsOneWidget);
  });

  testWidgets('paid summary wraps on a narrow screen with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: const GroupPaymentCoverageSummary(
              totalAmount: 1234567,
              paidByUser: 1000000,
              paidByOthers: 234567,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Paid by:'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

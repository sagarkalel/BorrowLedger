import 'dart:convert';

import 'package:borrow_ledger/presentation/widgets/settings_drawer.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _backup({int format = 3}) {
  return {
    'backup_format': format,
    'data': {
      'contacts': [
        {'id': 1, 'name': 'Aadarsh'},
        {'id': 2, 'name': 'Other'},
      ],
      'transactions': [
        {
          'id': 1,
          'contact_id': 1,
          'type': 'lend',
          'transaction_category': 'split',
          'source_type': 'split',
          'source_id': 7,
          'amount': 100.0,
        },
      ],
      'expenses': [],
      'split_expenses': [
        {
          'id': 7,
          'total_amount': 200.0,
          'paid_by_user': 200.0,
          'allocation_mode': 'legacy',
          'settlement_mode': 'edge_ledger',
        },
      ],
      'split_participants': [
        {
          'id': 10,
          'split_id': 7,
          'contact_id': 1,
          'share_amount': 100.0,
          'expense_paid': 0.0,
          'paid': 0.0,
          'status': 'pending',
        },
      ],
      'split_bills': [],
      'split_bill_shares': [],
      'split_obligations': [
        {
          'id': 100,
          'split_id': 7,
          'from_participant_id': 10,
          'to_participant_id': null,
          'amount_paise': 10000,
          'route_order': 0,
        },
      ],
      'split_payment_events': [],
      'contact_settlements': [],
      'contact_settlement_effects': [],
      'split_review_audit': [],
      'udhari_items': [],
      'udhari_quantities': [],
      'shared_spend_purposes': [],
    },
  };
}

Map<String, dynamic> _paymentEvent({
  required int id,
  required int amountPaise,
  int? reversesEventId,
}) {
  return {
    'id': id,
    'obligation_id': 100,
    'amount_paise': amountPaise,
    'source_type': reversesEventId == null
        ? 'group_detail'
        : 'reversal:Correction',
    'source_id': reversesEventId,
    'reverses_event_id': reversesEventId,
    'date': '2026-11-05T12:00:00.000',
  };
}

void main() {
  test('format four accepts older group rows with zero adjustments', () {
    final rows = SettingsDrawer.parseBackupRowsForTesting(
      jsonEncode(_backup(format: 4)),
    );
    expect(rows['split_expenses']!.single['total_amount'], 200.0);
  });

  test(
    'new backup accepts balanced obligations and preserved contact balance',
    () {
      final rows = SettingsDrawer.parseBackupRowsForTesting(
        jsonEncode(_backup()),
      );
      expect(rows['split_expenses']!.single['settlement_mode'], 'edge_ledger');
      expect(rows['split_obligations']!.single['amount_paise'], 10000);
    },
  );

  test('old backup with insufficient settlement history enters review', () {
    final backup = _backup(format: 2);
    final data = backup['data'] as Map<String, dynamic>;
    (data['split_expenses'] as List).single.remove('settlement_mode');
    data.remove('split_obligations');
    data.remove('split_payment_events');
    data.remove('contact_settlements');
    data.remove('contact_settlement_effects');
    data.remove('split_review_audit');
    final rows = SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup));
    expect(
      rows['split_expenses']!.single['settlement_mode'],
      'review_required',
    );
  });

  test('rejects an obligation that disagrees with payer and share totals', () {
    final backup = _backup();
    final data = backup['data'] as Map<String, dynamic>;
    (data['split_obligations'] as List).single['amount_paise'] = 9000;
    (data['transactions'] as List).single['amount'] = 90.0;
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('rejects a settled label while a group payment remains', () {
    final backup = _backup();
    final data = backup['data'] as Map<String, dynamic>;
    (data['split_expenses'] as List).single['status'] = 'settled';
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('rejects an effect linked to another contact obligation', () {
    final backup = _backup();
    final data = backup['data'] as Map<String, dynamic>;
    data['contact_settlements'] = [
      {'id': 3, 'contact_id': 2},
    ];
    data['contact_settlement_effects'] = [
      {
        'id': 4,
        'settlement_id': 3,
        'effect_type': 'split_participant',
        'split_id': 7,
        'split_obligation_id': 100,
        'direction': 'lend',
      },
    ];
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('rejects missing v3 tables and unknown settlement modes', () {
    final missing = _backup();
    (missing['data'] as Map<String, dynamic>).remove('contact_settlements');
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(missing)),
      throwsFormatException,
    );
    final unknown = _backup();
    ((unknown['data'] as Map<String, dynamic>)['split_expenses'] as List)
            .single['settlement_mode'] =
        'unknown';
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(unknown)),
      throwsFormatException,
    );
  });

  test('accepts a payment and its exact reversal', () {
    final backup = _backup();
    (backup['data'] as Map<String, dynamic>)['split_payment_events'] = [
      _paymentEvent(id: 200, amountPaise: 1000),
      _paymentEvent(id: 201, amountPaise: -1000, reversesEventId: 200),
    ];
    final rows = SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup));
    expect(rows['split_payment_events'], hasLength(2));
  });

  test('rejects a negative payment without a reversal reference', () {
    final backup = _backup();
    (backup['data'] as Map<String, dynamic>)['split_payment_events'] = [
      _paymentEvent(id: 199, amountPaise: 1000),
      _paymentEvent(id: 200, amountPaise: -1000),
    ];
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('rejects a positive payment with a reversal reference', () {
    final backup = _backup();
    final data = backup['data'] as Map<String, dynamic>;
    data['split_payment_events'] = [
      _paymentEvent(id: 200, amountPaise: 1000),
      _paymentEvent(id: 201, amountPaise: 1000, reversesEventId: 200),
    ];
    (data['transactions'] as List).single['amount'] = 80.0;
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('rejects two reversals of the same payment', () {
    final backup = _backup();
    (backup['data'] as Map<String, dynamic>)['split_payment_events'] = [
      _paymentEvent(id: 200, amountPaise: 1000),
      _paymentEvent(id: 201, amountPaise: -1000, reversesEventId: 200),
      _paymentEvent(id: 202, amountPaise: -1000, reversesEventId: 200),
      _paymentEvent(id: 203, amountPaise: 1000),
    ];
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('rejects a reversal with a different amount', () {
    final backup = _backup();
    final data = backup['data'] as Map<String, dynamic>;
    data['split_payment_events'] = [
      _paymentEvent(id: 200, amountPaise: 1000),
      _paymentEvent(id: 201, amountPaise: -999, reversesEventId: 200),
    ];
    (data['transactions'] as List).single['amount'] = 99.99;
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });

  test('contact group payment requires matching settlement and effect', () {
    final backup = _backup();
    final data = backup['data'] as Map<String, dynamic>;
    (data['transactions'] as List).single['amount'] = 90.0;
    data['contact_settlements'] = [
      {'id': 5, 'contact_id': 1},
    ];
    data['contact_settlement_effects'] = [
      {
        'id': 6,
        'settlement_id': 5,
        'effect_type': 'split_participant',
        'split_id': 7,
        'split_obligation_id': 100,
        'amount': 10.0,
        'direction': 'lend',
      },
    ];
    data['split_payment_events'] = [
      {
        ..._paymentEvent(id: 200, amountPaise: 1000),
        'source_type': 'contact_settlement',
        'source_id': 5,
      },
    ];
    expect(
      SettingsDrawer.parseBackupRowsForTesting(
        jsonEncode(backup),
      )['split_payment_events'],
      hasLength(1),
    );

    (data['split_payment_events'] as List).single['source_id'] = 999;
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
    (data['split_payment_events'] as List).single['source_id'] = 5;
    (data['contact_settlement_effects'] as List).single['amount'] = 9.0;
    expect(
      () => SettingsDrawer.parseBackupRowsForTesting(jsonEncode(backup)),
      throwsFormatException,
    );
  });
}

import 'package:flutter_contacts/flutter_contacts.dart';

import '../database/database_helper.dart';
import '../models/contact_model.dart';

class ContactRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper();

  /* =======================
     PERMISSIONS
  ======================== */

  Future<bool> requestContactsPermission() async {
    final status = await FlutterContacts.permissions.request(
      PermissionType.read,
    );
    return status == PermissionStatus.granted ||
        status == PermissionStatus.limited;
  }

  Future<List<Contact>> getPhoneContacts() async {
    if (!await requestContactsPermission()) {
      throw Exception('Contacts permission denied');
    }

    return FlutterContacts.getAll(
      properties: {
        ContactProperty.phone,
        ContactProperty.email,
        ContactProperty.photoThumbnail,
        ContactProperty.photoFullRes,
      },
    );
  }

  /* =======================
     WRITE OPERATIONS
  ======================== */

  Future<int> createContact(ContactModel contact) async {
    return _dbHelper.insert('contacts', contact.toMap());
  }

  Future<int> updateContact(ContactModel contact) async {
    return _dbHelper.update(
      'contacts',
      contact.copyWith(updatedAt: DateTime.now()).toMap(),
      where: 'id = ?',
      whereArgs: [contact.id],
    );
  }

  Future<int> deleteContact(int id) async {
    return _dbHelper.transaction((txn) async {
      final referenced = await txn.rawQuery(
        '''
      SELECT 1 FROM split_bill_shares s
      JOIN split_bills b ON b.id = s.bill_id
      JOIN split_expenses e ON e.id = b.split_id
      WHERE s.contact_id = ?
      UNION
      SELECT 1 FROM split_bills b
      JOIN split_expenses e ON e.id = b.split_id
      WHERE b.paid_by_contact_id = ?
      UNION
      SELECT 1 FROM split_participants p
      JOIN split_expenses e ON e.id = p.split_id
      WHERE p.contact_id = ?
      UNION
      SELECT 1 FROM contact_settlements cs
      WHERE cs.contact_id = ?
      LIMIT 1
    ''',
        [id, id, id, id],
      );
      if (referenced.isNotEmpty) {
        throw StateError(
          'This contact has recorded group or settlement history and cannot be deleted.',
        );
      }
      return txn.delete('contacts', where: 'id = ?', whereArgs: [id]);
    });
  }

  /* =======================
     READ OPERATIONS (ALL → ContactSummary)
  ======================== */

  /// All contacts with summary and pagination
  Future<List<ContactSummary>> getAllContacts({int? limit, int? offset}) async {
    final rows = await _dbHelper.rawQuery(
      _buildContactSummaryQuery(
        orderBy: 'c.name ASC',
        limit: limit,
        offset: offset,
      ),
    );
    return rows.map(_mapToContactSummary).toList();
  }

  /// Dashboard / recent contacts (only contacts with transactions)
  Future<List<ContactSummary>> getAllContactsWithSummary({
    int? limit,
    int? offset,
  }) async {
    final rows = await _dbHelper.rawQuery(
      _buildContactSummaryQuery(
        having: 'transaction_count > 0',
        orderBy: 'last_transaction_date DESC',
        limit: limit,
        offset: offset,
      ),
    );
    return rows.map(_mapToContactSummary).toList();
  }

  /// Contacts for person pickers: recently used contacts first, then any
  /// saved contacts without transactions so manual duplicates are avoidable.
  Future<List<ContactModel>> getContactsForPicker() async {
    final recentContacts = await getAllContactsWithSummary();
    final allContacts = await getAllContacts();
    final merged = <ContactModel>[];
    final seenIds = <int>{};
    final seenFallbackKeys = <String>{};

    void addContact(ContactModel contact) {
      final id = contact.id;
      if (id != null) {
        if (!seenIds.add(id)) return;
      } else {
        final key =
            '${contact.name.trim().toLowerCase()}|${contact.phone?.trim() ?? ''}';
        if (!seenFallbackKeys.add(key)) return;
      }
      merged.add(contact);
    }

    for (final summary in recentContacts) {
      addContact(summary.contact);
    }
    for (final summary in allContacts) {
      addContact(summary.contact);
    }
    return merged;
  }

  /// Single contact summary
  Future<ContactSummary?> getContactById(int contactId) async {
    final rows = await _dbHelper.rawQuery(
      _buildContactSummaryQuery(where: 'c.id = ?'),
      [contactId],
    );

    if (rows.isEmpty) return null;
    return _mapToContactSummary(rows.first);
  }

  /// Search contacts with pagination
  Future<List<ContactSummary>> searchContacts(
    String query, {
    int? limit,
    int? offset,
    bool onlyWithTransactions = false,
  }) async {
    if (query.trim().isEmpty) return [];

    final searchTerm = '%${query.trim()}%';
    final sql = StringBuffer('''
      SELECT
        c.*,
        COUNT(t.id) AS transaction_count,
        COALESCE(SUM(CASE WHEN t.type = 'lend' AND
          COALESCE(se.settlement_mode, '') != 'review_required'
          THEN t.amount ELSE 0 END), 0) AS total_lent,
        COALESCE(SUM(CASE WHEN t.type = 'borrow' AND
          COALESCE(se.settlement_mode, '') != 'review_required'
          THEN t.amount ELSE 0 END), 0) AS total_borrowed,
        COALESCE(SUM(CASE WHEN se.settlement_mode = 'review_required' AND
          t.type = 'lend' THEN t.amount
          WHEN se.settlement_mode = 'review_required' AND
          t.type = 'borrow' THEN -t.amount ELSE 0 END), 0)
          AS unverified_split_net,
        (SELECT COUNT(*) FROM split_participants sp
          JOIN split_expenses review_split ON review_split.id = sp.split_id
          WHERE sp.contact_id = c.id
            AND review_split.settlement_mode = 'review_required')
          AS unverified_split_count,
        MAX(COALESCE(t.updated_at, t.created_at, t.date)) AS last_transaction_date
      FROM contacts c
      LEFT JOIN transactions t ON c.id = t.contact_id
      LEFT JOIN split_expenses se ON se.id = t.source_id AND
        t.source_type = 'split' AND t.transaction_category = 'split'
      WHERE LOWER(c.name) LIKE LOWER(?) OR c.phone LIKE ?
      GROUP BY c.id
      ${onlyWithTransactions ? 'HAVING transaction_count > 0' : ''}
      ORDER BY c.name ASC
    ''');

    if (limit != null) {
      sql.write(' LIMIT $limit');
      if (offset != null) {
        sql.write(' OFFSET $offset');
      }
    }

    final rows = await _dbHelper.rawQuery(sql.toString(), [
      searchTerm,
      searchTerm,
    ]);

    return rows.map(_mapToContactSummary).toList();
  }

  /// Get contact count (for pagination)
  Future<int> getContactCount({
    bool onlyWithTransactions = false,
    String? searchQuery,
  }) async {
    final whereParts = <String>[];
    final args = <dynamic>[];

    if (onlyWithTransactions) {
      whereParts.add(
        'EXISTS (SELECT 1 FROM transactions t WHERE t.contact_id = c.id)',
      );
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      whereParts.add('(LOWER(c.name) LIKE LOWER(?) OR c.phone LIKE ?)');
      final searchTerm = '%${searchQuery.trim()}%';
      args.addAll([searchTerm, searchTerm]);
    }

    final where = whereParts.isEmpty ? '' : 'WHERE ${whereParts.join(' AND ')}';
    final result = await _dbHelper.rawQuery('''
      SELECT COUNT(DISTINCT c.id) as count
      FROM contacts c
      $where
    ''', args);

    return (result.first['count'] as int?) ?? 0;
  }

  /* =======================
     SQL BASE + MAPPER
  ======================== */

  static const String _contactSummarySelectFrom = '''
    SELECT
      c.*,
      COUNT(t.id) AS transaction_count,
      COALESCE(SUM(CASE WHEN t.type = 'lend' AND
        COALESCE(se.settlement_mode, '') != 'review_required'
        THEN t.amount ELSE 0 END), 0) AS total_lent,
      COALESCE(SUM(CASE WHEN t.type = 'borrow' AND
        COALESCE(se.settlement_mode, '') != 'review_required'
        THEN t.amount ELSE 0 END), 0) AS total_borrowed,
      COALESCE(SUM(CASE WHEN se.settlement_mode = 'review_required' AND
        t.type = 'lend' THEN t.amount
        WHEN se.settlement_mode = 'review_required' AND
        t.type = 'borrow' THEN -t.amount ELSE 0 END), 0)
        AS unverified_split_net,
      (SELECT COUNT(*) FROM split_participants sp
        JOIN split_expenses review_split ON review_split.id = sp.split_id
        WHERE sp.contact_id = c.id
          AND review_split.settlement_mode = 'review_required')
        AS unverified_split_count,
      MAX(COALESCE(t.updated_at, t.created_at, t.date)) AS last_transaction_date
    FROM contacts c
    LEFT JOIN transactions t ON c.id = t.contact_id
    LEFT JOIN split_expenses se ON se.id = t.source_id AND
      t.source_type = 'split' AND t.transaction_category = 'split'
  ''';

  String _buildContactSummaryQuery({
    String? where,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    final sql = StringBuffer(_contactSummarySelectFrom);
    if (where != null && where.trim().isNotEmpty) {
      sql.write(' WHERE $where');
    }
    sql.write(' GROUP BY c.id');
    if (having != null && having.trim().isNotEmpty) {
      sql.write(' HAVING $having');
    }
    if (orderBy != null && orderBy.trim().isNotEmpty) {
      sql.write(' ORDER BY $orderBy');
    }
    if (limit != null) {
      sql.write(' LIMIT $limit');
      if (offset != null) {
        sql.write(' OFFSET $offset');
      }
    }
    return sql.toString();
  }

  ContactSummary _mapToContactSummary(Map<String, dynamic> row) {
    final contact = ContactModel.fromMap(row);

    final totalLent = (row['total_lent'] as num?)?.toDouble() ?? 0.0;
    final totalBorrowed = (row['total_borrowed'] as num?)?.toDouble() ?? 0.0;

    return ContactSummary(
      contact: contact,
      transactionCount: row['transaction_count'] as int,
      totalLent: totalLent,
      totalBorrowed: totalBorrowed,
      netBalance: totalLent - totalBorrowed,
      unverifiedSplitNet:
          (row['unverified_split_net'] as num?)?.toDouble() ?? 0,
      unverifiedSplitCount:
          (row['unverified_split_count'] as num?)?.toInt() ?? 0,
      lastTransactionDate: row['last_transaction_date'] != null
          ? DateTime.parse(row['last_transaction_date'] as String)
          : null,
    );
  }

  Future<ContactModel?> getContactByPhone(String phone) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) return null;

    final List<Map<String, dynamic>> maps = await _dbHelper.query(
      'contacts',
      where: 'phone = ?',
      whereArgs: [cleanPhone],
      limit: 1,
    );

    if (maps.isEmpty) return null;
    return ContactModel.fromMap(maps.first);
  }
}

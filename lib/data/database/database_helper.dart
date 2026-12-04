import 'dart:developer';

import 'package:borrow_ledger/core/utils/split_obligation_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;

  factory DatabaseHelper() => _instance;

  DatabaseHelper._internal();

  /// Opens an isolated database through the configured sqflite factory.
  /// Only test code should replace the singleton connection.
  Future<void> openForTesting(String path) async {
    await _database?.close();
    _database = await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    );
  }

  Future<void> closeForTesting() async {
    await _database?.close();
    _database = null;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), AppConstants.dbName);
    log('DatabaseHelper: Initializing database at $path');

    return await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        log('DatabaseHelper: Foreign keys enabled');
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    log('DatabaseHelper: Creating database tables (version $version)');

    // Contacts table
    await db.execute('''
    CREATE TABLE contacts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      email TEXT,
      upi_id TEXT,
      avatar TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
    log('DatabaseHelper: Contacts table created');

    // Transactions table with all fields
    await db.execute('''
    CREATE TABLE transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      transaction_category TEXT NOT NULL DEFAULT 'cash',
      contact_id INTEGER NOT NULL,
      amount REAL NOT NULL,
      description TEXT,
      date TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      item_name TEXT,
      quantity TEXT,
	      expected_date TEXT,
      paid_amount REAL,
      is_settlement INTEGER NOT NULL DEFAULT 0,
      source_type TEXT,
      source_id INTEGER,
      shared_total_amount REAL,
      shared_user_share REAL,
      shared_contact_share REAL,
      shared_paid_by_user INTEGER,
	      FOREIGN KEY (contact_id) REFERENCES contacts (id) ON DELETE CASCADE
	    )
  ''');
    log('DatabaseHelper: Transactions table created');

    // Udhari items table
    await db.execute('''
    CREATE TABLE udhari_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      item_name TEXT NOT NULL UNIQUE,
      usage_count INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
    log('DatabaseHelper: Udhari items table created');

    // Udhari quantities table
    await db.execute('''
    CREATE TABLE udhari_quantities (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      quantity TEXT NOT NULL UNIQUE,
      usage_count INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
    log('DatabaseHelper: Udhari quantities table created');

    // Shared spend purposes table
    await db.execute('''
    CREATE TABLE shared_spend_purposes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      purpose TEXT NOT NULL UNIQUE,
      usage_count INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
    log('DatabaseHelper: Shared spend purposes table created');

    // Expenses table
    await db.execute('''
    CREATE TABLE expenses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      amount REAL NOT NULL,
      category TEXT NOT NULL,
      description TEXT,
      date TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
    log('DatabaseHelper: Expenses table created');

    // Split expenses table with status column
    await db.execute('''
    CREATE TABLE split_expenses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      total_amount REAL NOT NULL,
      paid_by_user REAL NOT NULL,
      description TEXT,
      date TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      allocation_mode TEXT NOT NULL DEFAULT 'legacy',
      settlement_mode TEXT NOT NULL DEFAULT 'edge_ledger',
      settlement_route_mode TEXT NOT NULL DEFAULT 'optimized',
      settlement_mediator_contact_id INTEGER,
      discount_mode TEXT NOT NULL DEFAULT 'amount',
      discount_input INTEGER NOT NULL DEFAULT 0,
      discount_amount_paise INTEGER NOT NULL DEFAULT 0,
      checkout_payer_contact_id INTEGER,
      checkout_payer_chosen INTEGER NOT NULL DEFAULT 0,
      generated_synced_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');
    log('DatabaseHelper: Split expenses table created');

    await _createSplitBillsTable(db);
    await _createSplitBillSharesTable(db);

    // Split participants table
    await db.execute('''
    CREATE TABLE split_participants (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      split_id INTEGER NOT NULL,
      contact_id INTEGER NOT NULL,
      share_amount REAL NOT NULL,
      expense_paid REAL NOT NULL DEFAULT 0,
      paid REAL NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'pending',
      FOREIGN KEY (split_id) REFERENCES split_expenses (id) ON DELETE CASCADE,
      FOREIGN KEY (contact_id) REFERENCES contacts (id) ON DELETE CASCADE
    )
  ''');
    log('DatabaseHelper: Split participants table created');

    await _createContactSettlementTables(db);
    await _createSplitSettlementTables(db);
    await _createReceiptAttachmentsTable(db);

    // Create indexes
    await _createIndexes(db);
  }

  Future<void> _createIndexes(Database db) async {
    log('DatabaseHelper: Creating indexes...');

    // Transaction indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_contact ON transactions(contact_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_activity ON transactions(updated_at DESC, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_type ON transactions(type)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions(transaction_category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_settlement ON transactions(is_settlement)',
    );

    // Composite indexes for common queries
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_contact_date ON transactions(contact_id, date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_contact_category_date ON transactions(contact_id, transaction_category, date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_contact_activity ON transactions(contact_id, updated_at DESC, created_at DESC, date DESC, id DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_contact_category_activity ON transactions(contact_id, transaction_category, updated_at DESC, created_at DESC, date DESC, id DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_type_category ON transactions(type, transaction_category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_source ON transactions(source_type, source_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_contact_split_source ON transactions(contact_id, transaction_category, source_type, source_id)',
    );

    // Contact settlement indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_contact_settlements_contact_date ON contact_settlements(contact_id, date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_contact_settlement_effects_settlement ON contact_settlement_effects(settlement_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_contact_settlement_effects_transaction ON contact_settlement_effects(transaction_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_contact_settlement_effects_split ON contact_settlement_effects(split_id, split_participant_id)',
    );

    // Contact search index
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_contacts_name ON contacts(name COLLATE NOCASE)',
    );

    // Udhari items indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_udhari_items_name ON udhari_items(item_name COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_udhari_items_usage ON udhari_items(usage_count DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_udhari_quantities_quantity ON udhari_quantities(quantity COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_udhari_quantities_usage ON udhari_quantities(usage_count DESC)',
    );

    await _createSharedSpendPurposeTable(db);
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shared_spend_purposes_name ON shared_spend_purposes(purpose COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shared_spend_purposes_usage ON shared_spend_purposes(usage_count DESC)',
    );

    // Expense indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_activity ON expenses(updated_at DESC, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_category ON expenses(category)',
    );

    // Split expenses indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_date ON split_expenses(date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_activity ON split_expenses(updated_at DESC, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_date_activity ON split_expenses(date DESC, updated_at DESC, created_at DESC, id DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_status ON split_expenses(status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_route ON split_expenses(settlement_route_mode, settlement_mediator_contact_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_sync ON split_expenses(generated_synced_at, updated_at, status)',
    );

    // Split bills indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_bills_split ON split_bills(split_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_bills_contact ON split_bills(paid_by_contact_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_bills_date ON split_bills(date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_bill_shares_bill ON split_bill_shares(bill_id)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_split_bill_shares_user ON split_bill_shares(bill_id) WHERE contact_id IS NULL',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_split_bill_shares_contact ON split_bill_shares(bill_id, contact_id) WHERE contact_id IS NOT NULL',
    );

    // Split participants indexes
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_participants_split ON split_participants(split_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_participants_contact ON split_participants(contact_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_participants_contact_split ON split_participants(contact_id, split_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_participants_status ON split_participants(status)',
    );

    log('DatabaseHelper: All indexes created successfully');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    log(
      'DatabaseHelper: Upgrading database from version $oldVersion to $newVersion',
    );

    // Since you mentioned all users are new, we can keep this minimal
    // But keeping migration logic for safety

    if (oldVersion < 2) {
      log('DatabaseHelper: Upgrading to version 2 - Adding avatar column');
      await db.execute('ALTER TABLE contacts ADD COLUMN avatar TEXT');
    }

    if (oldVersion < 3) {
      log(
        'DatabaseHelper: Upgrading to version 3 - Recreating transactions table with foreign keys',
      );
      await db.execute('''
      CREATE TABLE transactions_new (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        contact_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        description TEXT,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (contact_id) REFERENCES contacts (id) ON DELETE CASCADE
      )
    ''');

      await db.execute('''
      INSERT INTO transactions_new
      SELECT id, type, contact_id, amount, description, date, created_at, updated_at
      FROM transactions
    ''');

      await db.execute('DROP TABLE transactions');
      await db.execute('ALTER TABLE transactions_new RENAME TO transactions');
    }

    if (oldVersion < 4) {
      log('DatabaseHelper: Upgrading to version 4 - Adding udhari fields');

      await db.execute(
        'ALTER TABLE transactions ADD COLUMN transaction_category TEXT NOT NULL DEFAULT "cash"',
      );
      await db.execute('ALTER TABLE transactions ADD COLUMN item_name TEXT');
      await db.execute('ALTER TABLE transactions ADD COLUMN quantity TEXT');
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN expected_date TEXT',
      );
      await db.execute('ALTER TABLE transactions ADD COLUMN paid_amount REAL');

      log('DatabaseHelper: Udhari fields added successfully');
    }

    if (oldVersion < 5) {
      log('DatabaseHelper: Upgrading to version 5 - Adding settlement flag');

      await db.execute(
        'ALTER TABLE transactions ADD COLUMN is_settlement INTEGER NOT NULL DEFAULT 0',
      );

      // Migrate existing settlement transactions
      await db.execute('''
        UPDATE transactions 
        SET is_settlement = 1 
        WHERE description LIKE '%ettlement%' OR description LIKE '%Settle%'
      ''');

      log('DatabaseHelper: Settlement flag added');
    }

    if (oldVersion < 6) {
      log(
        'DatabaseHelper: Upgrading to version 6 - Adding udhari_items and split status/paid',
      );

      // Create udhari_items table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS udhari_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          item_name TEXT NOT NULL UNIQUE,
          usage_count INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');

      // Create indexes for udhari_items
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_udhari_items_name ON udhari_items(item_name COLLATE NOCASE)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_udhari_items_usage ON udhari_items(usage_count DESC)',
      );

      // Populate from existing transactions
      await db.execute('''
        INSERT INTO udhari_items (item_name, usage_count, created_at, updated_at)
        SELECT 
          item_name,
          COUNT(*) as usage_count,
          datetime('now') as created_at,
          datetime('now') as updated_at
        FROM transactions
        WHERE transaction_category = 'udhari' 
          AND item_name IS NOT NULL 
          AND TRIM(item_name) != ''
        GROUP BY LOWER(TRIM(item_name))
      ''');

      // Add status column to split_expenses if it doesn't exist
      try {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN status TEXT NOT NULL DEFAULT "pending"',
        );
        log('DatabaseHelper: Added status column to split_expenses');
      } catch (e) {
        log(
          'DatabaseHelper: Status column in split_expenses may already exist: $e',
        );
      }

      // Create index for split status
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_split_expenses_status ON split_expenses(status)',
      );

      // Add paid and status columns to split_participants
      try {
        await db.execute(
          'ALTER TABLE split_participants ADD COLUMN paid REAL NOT NULL DEFAULT 0',
        );
        log('DatabaseHelper: Added paid column to split_participants');
      } catch (e) {
        log(
          'DatabaseHelper: Paid column in split_participants may already exist: $e',
        );
      }

      try {
        await db.execute(
          'ALTER TABLE split_participants ADD COLUMN status TEXT NOT NULL DEFAULT "pending"',
        );
        log('DatabaseHelper: Added status column to split_participants');
      } catch (e) {
        log(
          'DatabaseHelper: Status column in split_participants may already exist: $e',
        );
      }

      // Create index for participant status
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_split_participants_status ON split_participants(status)',
      );

      // Migrate old is_paid column to new paid and status columns
      try {
        await db.execute('''
          UPDATE split_participants 
          SET status = CASE 
            WHEN is_paid = 1 THEN 'paid' 
            ELSE 'pending' 
          END
          WHERE status = 'pending'
        ''');
        log('DatabaseHelper: Migrated is_paid to status');
      } catch (e) {
        log('DatabaseHelper: Could not migrate is_paid data: $e');
      }

      log(
        'DatabaseHelper: Udhari items table and split status/paid columns added',
      );
    }

    if (oldVersion < 7) {
      log('DatabaseHelper: Upgrading to version 7 - Adding udhari_quantities');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS udhari_quantities (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          quantity TEXT NOT NULL UNIQUE,
          usage_count INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');

      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_udhari_quantities_quantity ON udhari_quantities(quantity COLLATE NOCASE)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_udhari_quantities_usage ON udhari_quantities(usage_count DESC)',
      );

      await db.execute('''
        INSERT OR IGNORE INTO udhari_quantities (quantity, usage_count, created_at, updated_at)
        SELECT 
          TRIM(quantity) as quantity,
          COUNT(*) as usage_count,
          datetime('now') as created_at,
          datetime('now') as updated_at
        FROM transactions
        WHERE transaction_category = 'udhari' 
          AND quantity IS NOT NULL 
          AND TRIM(quantity) != ''
        GROUP BY LOWER(TRIM(quantity))
      ''');

      log('DatabaseHelper: Udhari quantities table added');
    }

    if (oldVersion < 8) {
      log(
        'DatabaseHelper: Upgrading to version 8 - Adding transaction source links',
      );

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN source_type TEXT',
        );
      } catch (e) {
        log('DatabaseHelper: source_type column may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN source_id INTEGER',
        );
      } catch (e) {
        log('DatabaseHelper: source_id column may already exist: $e');
      }

      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_source ON transactions(source_type, source_id)',
      );

      log('DatabaseHelper: Transaction source links added');
    }

    if (oldVersion < 9) {
      log(
        'DatabaseHelper: Upgrading to version 9 - Adding participant expense payments',
      );

      try {
        await db.execute(
          'ALTER TABLE split_participants ADD COLUMN expense_paid REAL NOT NULL DEFAULT 0',
        );
      } catch (e) {
        log('DatabaseHelper: expense_paid column may already exist: $e');
      }

      log('DatabaseHelper: Participant expense payments added');
    }

    if (oldVersion < 10) {
      log(
        'DatabaseHelper: Upgrading to version 10 - Adding split settlement routing',
      );

      try {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN settlement_route_mode TEXT NOT NULL DEFAULT "optimized"',
        );
      } catch (e) {
        log('DatabaseHelper: settlement_route_mode may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN settlement_mediator_contact_id INTEGER',
        );
      } catch (e) {
        log(
          'DatabaseHelper: settlement_mediator_contact_id may already exist: $e',
        );
      }

      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_split_expenses_route ON split_expenses(settlement_route_mode, settlement_mediator_contact_id)',
      );

      log('DatabaseHelper: Split settlement routing added');
    }

    if (oldVersion < 11) {
      log(
        'DatabaseHelper: Upgrading to version 11 - Adding shared spend fields',
      );

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN shared_total_amount REAL',
        );
      } catch (e) {
        log('DatabaseHelper: shared_total_amount may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN shared_user_share REAL',
        );
      } catch (e) {
        log('DatabaseHelper: shared_user_share may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN shared_contact_share REAL',
        );
      } catch (e) {
        log('DatabaseHelper: shared_contact_share may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN shared_paid_by_user INTEGER',
        );
      } catch (e) {
        log('DatabaseHelper: shared_paid_by_user may already exist: $e');
      }

      await _createSharedSpendPurposeTable(db);

      log('DatabaseHelper: Shared spend fields added');
    }

    if (oldVersion < 12) {
      log(
        'DatabaseHelper: Upgrading to version 12 - Adding contact activity indexes',
      );
    }

    if (oldVersion < 13) {
      log('DatabaseHelper: Upgrading to version 13 - Adding split sync marker');

      try {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN generated_synced_at TEXT',
        );
      } catch (e) {
        log('DatabaseHelper: generated_synced_at may already exist: $e');
      }

      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_split_expenses_sync ON split_expenses(generated_synced_at, updated_at, status)',
      );
    }

    if (oldVersion < 14) {
      log('DatabaseHelper: Upgrading to version 14 - Adding split bill items');

      await _createSplitBillsTable(db);
      await _migrateExistingSplitsToBills(db);
    }

    if (oldVersion < 15) {
      log(
        'DatabaseHelper: Upgrading to version 15 - Adding contact settlement events',
      );

      await _createContactSettlementTables(db);
    }

    if (oldVersion < 16) {
      log('DatabaseHelper: Upgrading to version 16 - Adding UPI details');

      try {
        await db.execute('ALTER TABLE contacts ADD COLUMN upi_id TEXT');
      } catch (e) {
        log('DatabaseHelper: upi_id column may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE contact_settlements ADD COLUMN settlement_method TEXT NOT NULL DEFAULT "manual"',
        );
      } catch (e) {
        log('DatabaseHelper: settlement_method may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE contact_settlements ADD COLUMN payment_reference TEXT',
        );
      } catch (e) {
        log('DatabaseHelper: payment_reference may already exist: $e');
      }
    }

    if (oldVersion < 17) {
      await db.execute(
        "ALTER TABLE split_expenses ADD COLUMN allocation_mode TEXT NOT NULL DEFAULT 'legacy'",
      );
      await db.execute(
        'ALTER TABLE split_bills ADD COLUMN split_equally INTEGER NOT NULL DEFAULT 1',
      );
      await db.execute(
        'ALTER TABLE split_bills ADD COLUMN everyone_selection INTEGER NOT NULL DEFAULT 1',
      );
      await _createSplitBillSharesTable(db);
    }

    if (oldVersion < 18) {
      await db.execute(
        "ALTER TABLE split_expenses ADD COLUMN settlement_mode TEXT NOT NULL DEFAULT 'review_required'",
      );
      await db.execute(
        'ALTER TABLE contact_settlement_effects ADD COLUMN split_obligation_id INTEGER',
      );
      await _createSplitSettlementTables(db);
      await _migrateSafeSplitsToObligations(db);
    }

    if (oldVersion < 19) {
      final splitColumns = await db.rawQuery(
        'PRAGMA table_info(split_expenses)',
      );
      final names = splitColumns.map((column) => column['name']).toSet();
      if (!names.contains('discount_mode')) {
        await db.execute(
          "ALTER TABLE split_expenses ADD COLUMN discount_mode TEXT NOT NULL DEFAULT 'amount'",
        );
      }
      if (!names.contains('discount_input')) {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN discount_input INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (!names.contains('discount_amount_paise')) {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN discount_amount_paise INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (!names.contains('checkout_payer_contact_id')) {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN checkout_payer_contact_id INTEGER',
        );
      }
      if (!names.contains('checkout_payer_chosen')) {
        await db.execute(
          'ALTER TABLE split_expenses ADD COLUMN checkout_payer_chosen INTEGER NOT NULL DEFAULT 0',
        );
      }
      final billColumns = await db.rawQuery('PRAGMA table_info(split_bills)');
      if (!billColumns.any((column) => column['name'] == 'kind')) {
        await db.execute(
          "ALTER TABLE split_bills ADD COLUMN kind TEXT NOT NULL DEFAULT 'item'",
        );
      }
    }

    if (oldVersion < 20) {
      await _createReceiptAttachmentsTable(db);
    }

    // Ensure all indexes exist (for any version upgrade)
    await _createIndexes(db);
    log('DatabaseHelper: Database upgrade completed');
  }

  // Generic CRUD operations with error handling
  Future<int> insert(String table, Map<String, dynamic> data) async {
    try {
      final db = await database;
      final result = await db.insert(table, data);
      log('DatabaseHelper: Inserted into $table with id: $result');
      return result;
    } catch (e) {
      log('DatabaseHelper: Error inserting into $table - $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> query(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    try {
      final db = await database;
      return await db.query(
        table,
        where: where,
        whereArgs: whereArgs,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );
    } catch (e) {
      log('DatabaseHelper: Error querying $table - $e');
      rethrow;
    }
  }

  Future<int> update(
    String table,
    Map<String, dynamic> data, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    try {
      final db = await database;
      final result = await db.update(
        table,
        data,
        where: where,
        whereArgs: whereArgs,
      );
      log('DatabaseHelper: Updated $result row(s) in $table');
      return result;
    } catch (e) {
      log('DatabaseHelper: Error updating $table - $e');
      rethrow;
    }
  }

  Future<int> delete(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    try {
      final db = await database;
      final result = await db.delete(table, where: where, whereArgs: whereArgs);
      log('DatabaseHelper: Deleted $result row(s) from $table');
      return result;
    } catch (e) {
      log('DatabaseHelper: Error deleting from $table - $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> rawQuery(
    String query, [
    List<Object?>? arguments,
  ]) async {
    try {
      final db = await database;
      return await db.rawQuery(query, arguments);
    } catch (e) {
      log('DatabaseHelper: Error executing raw query - $e');
      log('DatabaseHelper: Query was: $query');
      rethrow;
    }
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }

  Future<void> ensureSharedSpendPurposeTable() async {
    final db = await database;
    await _createSharedSpendPurposeTable(db);
  }

  Future<int> rawInsert(String query, [List<Object?>? arguments]) async {
    try {
      final db = await database;
      return await db.rawInsert(query, arguments);
    } catch (e) {
      log('DatabaseHelper: Error executing raw insert - $e');
      rethrow;
    }
  }

  Future<int> rawUpdate(String query, [List<Object?>? arguments]) async {
    try {
      final db = await database;
      return await db.rawUpdate(query, arguments);
    } catch (e) {
      log('DatabaseHelper: Error executing raw update - $e');
      rethrow;
    }
  }

  Future<int> rawDelete(String query, [List<Object?>? arguments]) async {
    try {
      final db = await database;
      return await db.rawDelete(query, arguments);
    } catch (e) {
      log('DatabaseHelper: Error executing raw delete - $e');
      rethrow;
    }
  }

  // Export database for backup
  Future<String> exportDatabase() async {
    final db = await database;
    String path = db.path;
    log('DatabaseHelper: Database path: $path');
    return path;
  }

  // Close database
  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
      log('DatabaseHelper: Database closed');
    }
  }

  // Clear all data (for testing or reset)
  Future<void> clearAllData() async {
    log('DatabaseHelper: Clearing all data...');
    final db = await database;
    await _createSharedSpendPurposeTable(db);
    await _createSplitBillsTable(db);
    await _createSplitBillSharesTable(db);
    await _createContactSettlementTables(db);
    await _createSplitSettlementTables(db);
    await db.transaction((txn) async {
      for (final table in [
        'receipt_attachments',
        'split_review_audit',
        'contact_settlement_effects',
        'split_payment_events',
        'split_obligations',
        'contact_settlements',
        'split_bill_shares',
        'split_bills',
        'split_participants',
        'split_expenses',
        'expenses',
        'transactions',
        'contacts',
        'udhari_items',
        'udhari_quantities',
        'shared_spend_purposes',
      ]) {
        await txn.delete(table);
      }
    });
    log('DatabaseHelper: All data cleared');
  }

  // Get database statistics
  Future<Map<String, int>> getDatabaseStats() async {
    final db = await database;
    await _createSharedSpendPurposeTable(db);
    await _createContactSettlementTables(db);

    final contacts = await db.rawQuery(
      'SELECT COUNT(*) as count FROM contacts',
    );
    final transactions = await db.rawQuery(
      'SELECT COUNT(*) as count FROM transactions',
    );
    final expenses = await db.rawQuery(
      'SELECT COUNT(*) as count FROM expenses',
    );
    final splits = await db.rawQuery(
      'SELECT COUNT(*) as count FROM split_expenses',
    );
    final splitBills = await db.rawQuery(
      'SELECT COUNT(*) as count FROM split_bills',
    );
    final splitBillShares = await db.rawQuery(
      'SELECT COUNT(*) as count FROM split_bill_shares',
    );
    final udhariItems = await db.rawQuery(
      'SELECT COUNT(*) as count FROM udhari_items',
    );
    final udhariQuantities = await db.rawQuery(
      'SELECT COUNT(*) as count FROM udhari_quantities',
    );
    final sharedSpendPurposes = await db.rawQuery(
      'SELECT COUNT(*) as count FROM shared_spend_purposes',
    );
    final contactSettlements = await db.rawQuery(
      'SELECT COUNT(*) as count FROM contact_settlements',
    );

    return {
      'contacts': (contacts.first['count'] as int?) ?? 0,
      'transactions': (transactions.first['count'] as int?) ?? 0,
      'expenses': (expenses.first['count'] as int?) ?? 0,
      'splits': (splits.first['count'] as int?) ?? 0,
      'split_bills': (splitBills.first['count'] as int?) ?? 0,
      'split_bill_shares': (splitBillShares.first['count'] as int?) ?? 0,
      'udhari_items': (udhariItems.first['count'] as int?) ?? 0,
      'udhari_quantities': (udhariQuantities.first['count'] as int?) ?? 0,
      'shared_spend_purposes':
          (sharedSpendPurposes.first['count'] as int?) ?? 0,
      'contact_settlements': (contactSettlements.first['count'] as int?) ?? 0,
    };
  }

  Future<void> _createSharedSpendPurposeTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS shared_spend_purposes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        purpose TEXT NOT NULL UNIQUE,
        usage_count INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shared_spend_purposes_name ON shared_spend_purposes(purpose COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shared_spend_purposes_usage ON shared_spend_purposes(usage_count DESC)',
    );
  }

  Future<void> _createSplitBillsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        split_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'item',
        amount REAL NOT NULL,
        paid_by_user INTEGER NOT NULL DEFAULT 0,
        paid_by_contact_id INTEGER,
        date TEXT NOT NULL,
        note TEXT,
        split_equally INTEGER NOT NULL DEFAULT 1,
        everyone_selection INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (split_id) REFERENCES split_expenses (id) ON DELETE CASCADE,
        FOREIGN KEY (paid_by_contact_id) REFERENCES contacts (id) ON DELETE SET NULL
      )
    ''');
  }

  Future<void> _createSplitBillSharesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_bill_shares (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_id INTEGER NOT NULL,
        contact_id INTEGER,
        amount_paise INTEGER NOT NULL CHECK(amount_paise >= 0),
        FOREIGN KEY (bill_id) REFERENCES split_bills (id) ON DELETE CASCADE,
        FOREIGN KEY (contact_id) REFERENCES contacts (id) ON DELETE RESTRICT
      )
    ''');
  }

  Future<void> _createContactSettlementTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS contact_settlements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contact_id INTEGER NOT NULL,
        net_amount REAL NOT NULL,
        direction TEXT NOT NULL,
        direct_cleared REAL NOT NULL DEFAULT 0,
        split_cleared REAL NOT NULL DEFAULT 0,
        offset_amount REAL NOT NULL DEFAULT 0,
        is_partial INTEGER NOT NULL DEFAULT 0,
        settlement_method TEXT NOT NULL DEFAULT 'manual',
        payment_reference TEXT,
        note TEXT,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (contact_id) REFERENCES contacts (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS contact_settlement_effects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        settlement_id INTEGER NOT NULL,
        effect_type TEXT NOT NULL,
        amount REAL NOT NULL,
        direction TEXT NOT NULL,
        transaction_id INTEGER,
        split_id INTEGER,
        split_participant_id INTEGER,
        split_obligation_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (settlement_id) REFERENCES contact_settlements (id) ON DELETE CASCADE,
        FOREIGN KEY (transaction_id) REFERENCES transactions (id) ON DELETE SET NULL,
        FOREIGN KEY (split_id) REFERENCES split_expenses (id) ON DELETE SET NULL,
        FOREIGN KEY (split_participant_id) REFERENCES split_participants (id) ON DELETE SET NULL
      )
    ''');
  }

  Future<void> _createSplitSettlementTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_review_audit (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        split_id INTEGER NOT NULL,
        original_participants_json TEXT NOT NULL,
        original_effects_json TEXT NOT NULL,
        original_transactions_json TEXT NOT NULL,
        payment_assignments_json TEXT NOT NULL,
        note TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (split_id) REFERENCES split_expenses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_obligations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        split_id INTEGER NOT NULL,
        from_participant_id INTEGER,
        to_participant_id INTEGER,
        amount_paise INTEGER NOT NULL CHECK(amount_paise > 0),
        route_order INTEGER NOT NULL,
        CHECK(from_participant_id IS NOT to_participant_id),
        FOREIGN KEY (split_id) REFERENCES split_expenses(id) ON DELETE CASCADE,
        FOREIGN KEY (from_participant_id) REFERENCES split_participants(id) ON DELETE RESTRICT,
        FOREIGN KEY (to_participant_id) REFERENCES split_participants(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_payment_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        obligation_id INTEGER NOT NULL,
        amount_paise INTEGER NOT NULL CHECK(amount_paise != 0),
        source_type TEXT NOT NULL,
        source_id INTEGER,
        reverses_event_id INTEGER,
        date TEXT NOT NULL,
        FOREIGN KEY (obligation_id) REFERENCES split_obligations(id) ON DELETE RESTRICT,
        FOREIGN KEY (reverses_event_id) REFERENCES split_payment_events(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_obligations_split ON split_obligations(split_id, route_order)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_payment_events_obligation ON split_payment_events(obligation_id)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_split_payment_reversal ON split_payment_events(reverses_event_id) WHERE reverses_event_id IS NOT NULL',
    );
  }

  Future<void> _createReceiptAttachmentsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipt_attachments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        expense_id INTEGER UNIQUE,
        transaction_id INTEGER UNIQUE,
        split_id INTEGER UNIQUE,
        display_name TEXT NOT NULL,
        mime_type TEXT NOT NULL,
        relative_path TEXT NOT NULL UNIQUE,
        byte_size INTEGER NOT NULL CHECK(byte_size > 0 AND byte_size <= 5242880),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        CHECK(
          (expense_id IS NOT NULL) +
          (transaction_id IS NOT NULL) +
          (split_id IS NOT NULL) = 1
        ),
        CHECK(mime_type IN ('image/jpeg', 'application/pdf')),
        FOREIGN KEY (expense_id) REFERENCES expenses(id) ON DELETE CASCADE,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE,
        FOREIGN KEY (split_id) REFERENCES split_expenses(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_receipt_attachments_expense ON receipt_attachments(expense_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_receipt_attachments_transaction ON receipt_attachments(transaction_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_receipt_attachments_split ON receipt_attachments(split_id)',
    );
  }

  Future<void> _migrateSafeSplitsToObligations(Database db) async {
    final splitRows = await db.query('split_expenses');
    for (final row in splitRows) {
      final split = SplitExpenseModel.fromMap(row);
      final splitId = split.id!;
      if (split.status == AppConstants.statusSettled) continue;

      final participantRows = await db.query(
        'split_participants',
        where: 'split_id = ?',
        whereArgs: [splitId],
      );
      final participants = participantRows
          .map(SplitParticipantModel.fromMap)
          .toList();
      if (participants.any((participant) => participant.paid != 0)) continue;
      final effectRows = await db.query(
        'contact_settlement_effects',
        columns: ['id'],
        where: 'split_id = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      if (effectRows.isNotEmpty) continue;

      await db.execute('SAVEPOINT split_migration_$splitId');
      try {
        final obligations = SplitObligationCalculator.build(
          split,
          participants,
        );
        final contactByParticipant = {
          for (final participant in participants)
            participant.id!: participant.contactId,
        };
        final expected = <String, int>{};
        for (final obligation in obligations.where(
          (item) => item.affectsUser,
        )) {
          final participantId =
              obligation.fromParticipantId ?? obligation.toParticipantId!;
          final contactId = contactByParticipant[participantId]!;
          final type = obligation.userReceives
              ? AppConstants.typeLend
              : AppConstants.typeBorrow;
          final key = '$contactId:$type';
          expected.update(
            key,
            (amount) => amount + obligation.amountPaise,
            ifAbsent: () => obligation.amountPaise,
          );
        }
        final transactionRows = await db.query(
          'transactions',
          columns: ['contact_id', 'type', 'amount'],
          where: 'source_type = ? AND source_id = ?',
          whereArgs: [AppConstants.sourceTypeSplit, splitId],
        );
        final recorded = <String, int>{};
        for (final transaction in transactionRows) {
          final key = '${transaction['contact_id']}:${transaction['type']}';
          final paise = ((transaction['amount'] as num).toDouble() * 100)
              .round();
          recorded.update(
            key,
            (amount) => amount + paise,
            ifAbsent: () => paise,
          );
        }
        if (expected.length != recorded.length ||
            expected.keys.any((key) => expected[key] != recorded[key])) {
          await db.execute('RELEASE SAVEPOINT split_migration_$splitId');
          continue;
        }
        for (final obligation in obligations) {
          await db.insert('split_obligations', obligation.toMap());
        }
        await db.update(
          'split_expenses',
          {'settlement_mode': SplitExpenseModel.edgeLedgerSettlement},
          where: 'id = ?',
          whereArgs: [splitId],
        );
        await db.execute('RELEASE SAVEPOINT split_migration_$splitId');
      } catch (_) {
        await db.execute('ROLLBACK TO SAVEPOINT split_migration_$splitId');
        await db.execute('RELEASE SAVEPOINT split_migration_$splitId');
        // Keep incomplete or inconsistent historical records for review.
      }
    }
  }

  Future<void> _migrateExistingSplitsToBills(Database db) async {
    await db.delete('split_bills');

    await db.execute('''
      INSERT INTO split_bills (
        split_id,
        title,
        amount,
        paid_by_user,
        paid_by_contact_id,
        date,
        note,
        created_at,
        updated_at
      )
      SELECT
        id,
        title,
        paid_by_user,
        1,
        NULL,
        date,
        description,
        created_at,
        updated_at
      FROM split_expenses
      WHERE paid_by_user > 0.009
    ''');

    await db.execute('''
      INSERT INTO split_bills (
        split_id,
        title,
        amount,
        paid_by_user,
        paid_by_contact_id,
        date,
        note,
        created_at,
        updated_at
      )
      SELECT
        se.id,
        se.title,
        sp.expense_paid,
        0,
        sp.contact_id,
        se.date,
        se.description,
        se.created_at,
        se.updated_at
      FROM split_expenses se
      INNER JOIN split_participants sp ON se.id = sp.split_id
      WHERE sp.expense_paid > 0.009
    ''');

    await db.execute('''
      INSERT INTO split_bills (
        split_id,
        title,
        amount,
        paid_by_user,
        paid_by_contact_id,
        date,
        note,
        created_at,
        updated_at
      )
      SELECT
        se.id,
        se.title,
        se.total_amount,
        1,
        NULL,
        se.date,
        se.description,
        se.created_at,
        se.updated_at
      FROM split_expenses se
      WHERE NOT EXISTS (
        SELECT 1 FROM split_bills sb WHERE sb.split_id = se.id
      )
    ''');
  }
}

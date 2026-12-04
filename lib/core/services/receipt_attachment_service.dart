import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database/database_helper.dart';
import '../../data/models/receipt_attachment_model.dart';
import '../constants/app_constants.dart';

class ReceiptAttachmentConfig {
  static const int maxFileBytes = 5 * 1024 * 1024;
  static const String directoryName = 'receipt_attachments';
}

class ReceiptAttachmentService {
  static final ReceiptAttachmentService instance = ReceiptAttachmentService._();

  final DatabaseHelper _dbHelper;
  final Future<Directory> Function() supportDirectoryProvider;

  ReceiptAttachmentService._()
    : _dbHelper = DatabaseHelper(),
      supportDirectoryProvider = getApplicationSupportDirectory;

  ReceiptAttachmentService.forTesting({
    required DatabaseHelper databaseHelper,
    required this.supportDirectoryProvider,
  }) : _dbHelper = databaseHelper;

  Future<Directory> attachmentDirectory() async {
    final support = await supportDirectoryProvider();
    _cachedSupportPath = support.path;
    final directory = Directory(
      p.join(support.path, ReceiptAttachmentConfig.directoryName),
    );
    await directory.create(recursive: true);
    if (Platform.isIOS && !_backupExcluded) {
      final excluded = await const MethodChannel(
        'com.example.borrow_ledger/receipt_backup',
      ).invokeMethod<bool>('excludeFromBackup', {'path': directory.path});
      if (excluded != true) {
        throw StateError('Receipt storage could not be excluded from backups.');
      }
      _backupExcluded = true;
    }
    return directory;
  }

  bool _backupExcluded = false;

  Future<ReceiptAttachmentDraft> prepareImage({
    required String displayName,
    required List<int> sourceBytes,
  }) async {
    if (sourceBytes.isEmpty) {
      throw const FormatException('The selected image is empty.');
    }

    for (final settings in const [
      (width: 2560, quality: 92),
      (width: 2560, quality: 84),
      (width: 2048, quality: 78),
      (width: 1600, quality: 72),
    ]) {
      final compressed = await FlutterImageCompress.compressWithList(
        Uint8List.fromList(sourceBytes),
        minWidth: settings.width,
        minHeight: settings.width,
        quality: settings.quality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (compressed.isNotEmpty &&
          compressed.length <= ReceiptAttachmentConfig.maxFileBytes) {
        return ReceiptAttachmentDraft(
          displayName: _safeDisplayNameWithExtension(
            displayName,
            extension: 'jpg',
          ),
          mimeType: 'image/jpeg',
          bytes: compressed,
        );
      }
    }

    throw const FormatException(
      'The image could not be reduced to 5 MB while keeping it readable.',
    );
  }

  Future<ReceiptAttachmentDraft> prepareImageFile({
    required String displayName,
    required String sourcePath,
  }) async {
    for (final settings in const [
      (width: 2560, quality: 92),
      (width: 2560, quality: 84),
      (width: 2048, quality: 78),
      (width: 1600, quality: 72),
    ]) {
      final compressed = await FlutterImageCompress.compressWithFile(
        sourcePath,
        minWidth: settings.width,
        minHeight: settings.width,
        quality: settings.quality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (compressed != null &&
          compressed.isNotEmpty &&
          compressed.length <= ReceiptAttachmentConfig.maxFileBytes) {
        return ReceiptAttachmentDraft(
          displayName: _safeDisplayNameWithExtension(
            displayName,
            extension: 'jpg',
          ),
          mimeType: 'image/jpeg',
          bytes: compressed,
        );
      }
    }
    throw const FormatException(
      'The image could not be reduced to 5 MB while keeping it readable.',
    );
  }

  Future<ReceiptAttachmentDraft> preparePdf({
    required String displayName,
    required List<int> bytes,
  }) async {
    if (bytes.isEmpty || !_hasPdfSignature(bytes)) {
      throw const FormatException('The selected PDF is invalid.');
    }
    if (bytes.length > ReceiptAttachmentConfig.maxFileBytes) {
      throw const FormatException('Receipt files must be 5 MB or smaller.');
    }
    return ReceiptAttachmentDraft(
      displayName: _safeDisplayNameWithExtension(displayName, extension: 'pdf'),
      mimeType: 'application/pdf',
      bytes: bytes,
    );
  }

  Future<ReceiptAttachmentModel?> getForExpense(int expenseId) =>
      _getForOwner(ReceiptAttachmentOwnerType.expense, expenseId);

  Future<ReceiptAttachmentModel?> getForTransaction(int transactionId) =>
      _getForOwner(ReceiptAttachmentOwnerType.transaction, transactionId);

  Future<ReceiptAttachmentModel?> getForSplit(int splitId) =>
      _getForOwner(ReceiptAttachmentOwnerType.split, splitId);

  Future<ReceiptAttachmentModel?> getForOwner(
    ReceiptAttachmentOwnerType type,
    int id,
  ) => _getForOwner(type, id);

  Future<ReceiptAttachmentModel?> _getForOwner(
    ReceiptAttachmentOwnerType type,
    int id,
  ) async {
    final row = await _dbHelper.rawQuery(
      'SELECT * FROM receipt_attachments WHERE ${_ownerColumn(type)} = ? LIMIT 1',
      [id],
    );
    if (row.isEmpty) return null;
    return ReceiptAttachmentModel.fromMap(row.first);
  }

  Future<ReceiptAttachmentModel> saveForOwner({
    required ReceiptAttachmentOwnerType type,
    required int ownerId,
    required ReceiptAttachmentDraft draft,
  }) async {
    _validateDraft(draft);
    await _validateOwner(type, ownerId);

    final directory = await attachmentDirectory();
    final fileName = _uniqueFileName(draft.mimeType);
    final relativePath = p.posix.join(
      ReceiptAttachmentConfig.directoryName,
      fileName,
    );
    final target = File(p.join(directory.path, fileName));
    final now = DateTime.now().toIso8601String();
    final ownerColumn = _ownerColumn(type);
    final ownerValues = <String, Object?>{
      'expense_id': type == ReceiptAttachmentOwnerType.expense ? ownerId : null,
      'transaction_id': type == ReceiptAttachmentOwnerType.transaction
          ? ownerId
          : null,
      'split_id': type == ReceiptAttachmentOwnerType.split ? ownerId : null,
    };

    await target.writeAsBytes(draft.bytes, flush: true);
    ReceiptAttachmentModel? previous;
    try {
      await _dbHelper.transaction((txn) async {
        final rows = await txn.query(
          'receipt_attachments',
          where: '$ownerColumn = ?',
          whereArgs: [ownerId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          previous = ReceiptAttachmentModel.fromMap(rows.first);
          await txn.update(
            'receipt_attachments',
            {
              ...ownerValues,
              'display_name': draft.displayName,
              'mime_type': draft.mimeType,
              'relative_path': relativePath,
              'byte_size': draft.bytes.length,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: [previous!.id],
          );
        } else {
          await txn.insert('receipt_attachments', {
            ...ownerValues,
            'display_name': draft.displayName,
            'mime_type': draft.mimeType,
            'relative_path': relativePath,
            'byte_size': draft.bytes.length,
            'created_at': now,
            'updated_at': now,
          });
        }
      });
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    }

    if (previous != null && previous!.relativePath != relativePath) {
      try {
        await _deleteRelativePath(previous!.relativePath);
      } on FileSystemException {
        // Orphan cleanup removes the old file on the next app launch.
      }
    }
    return (await _getForOwner(type, ownerId))!;
  }

  Future<void> removeForOwner(
    ReceiptAttachmentOwnerType type,
    int ownerId,
  ) async {
    ReceiptAttachmentModel? existing;
    await _dbHelper.transaction((txn) async {
      final rows = await txn.query(
        'receipt_attachments',
        where: '${_ownerColumn(type)} = ?',
        whereArgs: [ownerId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      existing = ReceiptAttachmentModel.fromMap(rows.first);
      await txn.delete(
        'receipt_attachments',
        where: 'id = ?',
        whereArgs: [existing!.id],
      );
    });
    if (existing != null) {
      try {
        await _deleteRelativePath(existing!.relativePath);
      } on FileSystemException {
        // Orphan cleanup removes the old file on the next app launch.
      }
    }
  }

  Future<File?> resolveFile(ReceiptAttachmentModel attachment) async {
    await _supportPath;
    final path = _safeAbsolutePath(attachment.relativePath);
    if (path == null) return null;
    final file = File(path);
    return await file.exists() ? file : null;
  }

  Future<void> cleanupOrphanedFiles() async {
    final directory = await attachmentDirectory();
    final rows = await _dbHelper.query('receipt_attachments');
    final referenced = rows
        .map((row) => row['relative_path'] as String)
        .toSet();
    await for (final entity in directory.list(recursive: true)) {
      if (entity is! File) continue;
      final relative = p.posix.join(
        ReceiptAttachmentConfig.directoryName,
        p.relative(entity.path, from: directory.path).replaceAll(r'\', '/'),
      );
      if (!referenced.contains(relative)) {
        try {
          await entity.delete();
        } on FileSystemException {
          // A later cleanup pass can retry files temporarily held by a viewer.
        }
      }
    }
  }

  Future<void> clearAllFiles() async {
    final directory = await attachmentDirectory();
    if (await directory.exists()) {
      await for (final entity in directory.list(followLinks: false)) {
        await entity.delete(recursive: true);
      }
    }
    await directory.create(recursive: true);
  }

  Future<void> _validateOwner(
    ReceiptAttachmentOwnerType type,
    int ownerId,
  ) async {
    final row = switch (type) {
      ReceiptAttachmentOwnerType.expense => await _singleRow(
        'expenses',
        ownerId,
      ),
      ReceiptAttachmentOwnerType.split => await _singleRow(
        'split_expenses',
        ownerId,
      ),
      ReceiptAttachmentOwnerType.transaction => await _singleRow(
        'transactions',
        ownerId,
      ),
    };
    if (row == null) throw StateError('The expense no longer exists.');
    if (type == ReceiptAttachmentOwnerType.transaction) {
      final category = row['transaction_category'];
      final sourceType = row['source_type'];
      final isSettlement = row['is_settlement'] == 1;
      final allowedCategory = [
        AppConstants.categoryCash,
        AppConstants.categoryUdhari,
        AppConstants.categorySharedSpend,
      ].contains(category);
      if (!allowedCategory ||
          isSettlement ||
          sourceType == AppConstants.sourceTypeSplit ||
          (sourceType is String &&
              sourceType.startsWith('contact_settlement'))) {
        throw StateError('This transaction cannot have a receipt attachment.');
      }
    }
  }

  Future<Map<String, Object?>?> _singleRow(String table, int id) async {
    final rows = await _dbHelper.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  void _validateDraft(ReceiptAttachmentDraft draft) {
    if (draft.bytes.isEmpty ||
        draft.bytes.length > ReceiptAttachmentConfig.maxFileBytes) {
      throw const FormatException('Receipt files must be 5 MB or smaller.');
    }
    final valid = draft.mimeType == 'image/jpeg'
        ? _hasJpegSignature(draft.bytes)
        : draft.mimeType == 'application/pdf' && _hasPdfSignature(draft.bytes);
    if (!valid) throw const FormatException('The selected receipt is invalid.');
  }

  Future<void> _deleteRelativePath(String relativePath) async {
    await _supportPath;
    final absolute = _safeAbsolutePath(relativePath);
    if (absolute == null) return;
    final file = File(absolute);
    if (await file.exists()) await file.delete();
  }

  String? _safeAbsolutePath(String relativePath) {
    final normalized = relativePath.trim().replaceAll(r'\', '/');
    final parts = p.posix.split(normalized);
    if (normalized.startsWith('/') ||
        parts.length != 2 ||
        parts.first != ReceiptAttachmentConfig.directoryName ||
        parts.last == '.' ||
        parts.last == '..' ||
        parts.last.contains('/') ||
        parts.last.contains(r'\')) {
      return null;
    }
    return p.joinAll([_lastSupportPath, ...parts]);
  }

  String? _cachedSupportPath;
  Future<String> get _supportPath async =>
      _cachedSupportPath ??= (await supportDirectoryProvider()).path;

  String get _lastSupportPath {
    final cached = _cachedSupportPath;
    if (cached == null) {
      throw StateError('Receipt storage has not been initialized.');
    }
    return cached;
  }

  String _ownerColumn(ReceiptAttachmentOwnerType type) => switch (type) {
    ReceiptAttachmentOwnerType.expense => 'expense_id',
    ReceiptAttachmentOwnerType.transaction => 'transaction_id',
    ReceiptAttachmentOwnerType.split => 'split_id',
  };

  String _uniqueFileName(String mimeType) {
    final random = Random.secure();
    final token = List<int>.generate(
      16,
      (_) => random.nextInt(256),
    ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    final extension = mimeType == 'application/pdf' ? 'pdf' : 'jpg';
    return 'receipt_${DateTime.now().microsecondsSinceEpoch}_$token.$extension';
  }

  String _safeDisplayName(String value, {required String fallback}) {
    var name = p
        .basename(value.replaceAll(r'\', '/'))
        .replaceAll(RegExp(r'[\u0000-\u001f]'), '')
        .trim();
    if (name.isEmpty) name = fallback;
    if (name.length > 120) name = name.substring(name.length - 120);
    return name;
  }

  String _safeDisplayNameWithExtension(
    String value, {
    required String extension,
  }) {
    final safeName = _safeDisplayName(value, fallback: 'receipt.$extension');
    var baseName = p.basenameWithoutExtension(safeName).trim();
    if (baseName.isEmpty) baseName = 'receipt';
    final suffix = '.$extension';
    const maxLength = 120;
    if (baseName.length + suffix.length > maxLength) {
      baseName = baseName.substring(
        baseName.length - maxLength + suffix.length,
      );
    }
    return '$baseName$suffix';
  }

  bool _hasJpegSignature(List<int> bytes) =>
      bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;

  bool _hasPdfSignature(List<int> bytes) =>
      bytes.length >= 5 && String.fromCharCodes(bytes.take(5)) == '%PDF-';
}

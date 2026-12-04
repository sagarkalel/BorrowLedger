enum ReceiptAttachmentOwnerType { expense, transaction, split }

class ReceiptAttachmentModel {
  final int? id;
  final int? expenseId;
  final int? transactionId;
  final int? splitId;
  final String displayName;
  final String mimeType;
  final String relativePath;
  final int byteSize;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ReceiptAttachmentModel({
    this.id,
    this.expenseId,
    this.transactionId,
    this.splitId,
    required this.displayName,
    required this.mimeType,
    required this.relativePath,
    required this.byteSize,
    required this.createdAt,
    required this.updatedAt,
  });

  ReceiptAttachmentOwnerType? get ownerType {
    if (expenseId != null) return ReceiptAttachmentOwnerType.expense;
    if (transactionId != null) return ReceiptAttachmentOwnerType.transaction;
    if (splitId != null) return ReceiptAttachmentOwnerType.split;
    return null;
  }

  int? get ownerId => expenseId ?? transactionId ?? splitId;

  Map<String, dynamic> toMap() => {
    'id': id,
    'expense_id': expenseId,
    'transaction_id': transactionId,
    'split_id': splitId,
    'display_name': displayName,
    'mime_type': mimeType,
    'relative_path': relativePath,
    'byte_size': byteSize,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory ReceiptAttachmentModel.fromMap(Map<String, Object?> map) =>
      ReceiptAttachmentModel(
        id: (map['id'] as num?)?.toInt(),
        expenseId: (map['expense_id'] as num?)?.toInt(),
        transactionId: (map['transaction_id'] as num?)?.toInt(),
        splitId: (map['split_id'] as num?)?.toInt(),
        displayName: map['display_name'] as String,
        mimeType: map['mime_type'] as String,
        relativePath: map['relative_path'] as String,
        byteSize: (map['byte_size'] as num).toInt(),
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class ReceiptAttachmentDraft {
  final String displayName;
  final String mimeType;
  final List<int> bytes;

  const ReceiptAttachmentDraft({
    required this.displayName,
    required this.mimeType,
    required this.bytes,
  });
}

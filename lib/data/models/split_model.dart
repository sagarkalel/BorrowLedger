class SplitExpenseModel {
  static const legacyAllocation = 'legacy';
  static const perBillAllocation = 'per_bill';
  static const edgeLedgerSettlement = 'edge_ledger';
  static const reviewRequiredSettlement = 'review_required';
  static const discountAmount = 'amount';
  static const discountPercent = 'percent';
  final int? id;
  final String title;
  final double totalAmount;
  final double paidByUser;
  final String? description;
  final DateTime date;
  final String status; // pending, settled
  final String allocationMode;
  final String settlementMode;
  final String settlementRouteMode;
  final int? settlementMediatorContactId;
  final String discountMode;

  /// Paise for an amount, basis points (hundredths of a percent) for a rate.
  final int discountInput;
  final int discountAmountPaise;

  /// Null identifies the current user.
  final int? checkoutPayerContactId;
  final bool checkoutPayerChosen;
  final DateTime createdAt;
  final DateTime updatedAt;

  // For joined queries
  final List<SplitParticipantModel>? participants;
  final List<SplitBillModel>? bills;
  final List<SplitObligationModel>? obligations;

  SplitExpenseModel({
    this.id,
    required this.title,
    required this.totalAmount,
    required this.paidByUser,
    this.description,
    required this.date,
    required this.status,
    this.allocationMode = legacyAllocation,
    this.settlementMode = edgeLedgerSettlement,
    this.settlementRouteMode = 'optimized',
    this.settlementMediatorContactId,
    this.discountMode = discountAmount,
    this.discountInput = 0,
    this.discountAmountPaise = 0,
    this.checkoutPayerContactId,
    this.checkoutPayerChosen = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.participants,
    this.bills,
    this.obligations,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'total_amount': totalAmount,
      'paid_by_user': paidByUser,
      'description': description,
      'date': date.toIso8601String(),
      'status': status,
      'allocation_mode': allocationMode,
      'settlement_mode': settlementMode,
      'settlement_route_mode': settlementRouteMode,
      'settlement_mediator_contact_id': settlementMediatorContactId,
      'discount_mode': discountMode,
      'discount_input': discountInput,
      'discount_amount_paise': discountAmountPaise,
      'checkout_payer_contact_id': checkoutPayerContactId,
      'checkout_payer_chosen': checkoutPayerChosen ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory SplitExpenseModel.fromMap(Map<String, dynamic> map) {
    return SplitExpenseModel(
      id: map['id'] as int?,
      title: map['title'] as String,
      totalAmount: (map['total_amount'] as num).toDouble(),
      paidByUser: (map['paid_by_user'] as num).toDouble(),
      description: map['description'] as String?,
      date: DateTime.parse(map['date'] as String),
      status: map['status'] as String,
      allocationMode: map['allocation_mode'] as String? ?? legacyAllocation,
      settlementMode:
          map['settlement_mode'] as String? ?? reviewRequiredSettlement,
      settlementRouteMode:
          map['settlement_route_mode'] as String? ?? 'optimized',
      settlementMediatorContactId:
          map['settlement_mediator_contact_id'] as int?,
      discountMode: map['discount_mode'] as String? ?? discountAmount,
      discountInput: (map['discount_input'] as num?)?.toInt() ?? 0,
      discountAmountPaise: (map['discount_amount_paise'] as num?)?.toInt() ?? 0,
      checkoutPayerContactId: map['checkout_payer_contact_id'] as int?,
      checkoutPayerChosen:
          ((map['checkout_payer_chosen'] as num?)?.toInt() ?? 0) == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  SplitExpenseModel copyWith({
    int? id,
    String? title,
    double? totalAmount,
    double? paidByUser,
    String? description,
    DateTime? date,
    String? status,
    String? allocationMode,
    String? settlementMode,
    String? settlementRouteMode,
    int? settlementMediatorContactId,
    bool clearSettlementMediatorContactId = false,
    String? discountMode,
    int? discountInput,
    int? discountAmountPaise,
    int? checkoutPayerContactId,
    bool clearCheckoutPayerContactId = false,
    bool? checkoutPayerChosen,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<SplitParticipantModel>? participants,
    List<SplitBillModel>? bills,
    List<SplitObligationModel>? obligations,
  }) {
    return SplitExpenseModel(
      id: id ?? this.id,
      title: title ?? this.title,
      totalAmount: totalAmount ?? this.totalAmount,
      paidByUser: paidByUser ?? this.paidByUser,
      description: description ?? this.description,
      date: date ?? this.date,
      status: status ?? this.status,
      allocationMode: allocationMode ?? this.allocationMode,
      settlementMode: settlementMode ?? this.settlementMode,
      settlementRouteMode: settlementRouteMode ?? this.settlementRouteMode,
      settlementMediatorContactId: clearSettlementMediatorContactId
          ? null
          : (settlementMediatorContactId ?? this.settlementMediatorContactId),
      discountMode: discountMode ?? this.discountMode,
      discountInput: discountInput ?? this.discountInput,
      discountAmountPaise: discountAmountPaise ?? this.discountAmountPaise,
      checkoutPayerContactId: clearCheckoutPayerContactId
          ? null
          : (checkoutPayerContactId ?? this.checkoutPayerContactId),
      checkoutPayerChosen: checkoutPayerChosen ?? this.checkoutPayerChosen,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      participants: participants ?? this.participants,
      bills: bills ?? this.bills,
      obligations: obligations ?? this.obligations,
    );
  }
}

class SplitBillModel {
  static const itemKind = 'item';
  static const gstKind = 'gst';
  final int? id;
  final int splitId;
  final String title;
  final String kind;
  final double amount;
  final bool paidByUser;
  final int? paidByContactId;
  final DateTime date;
  final String? note;
  final bool splitEqually;
  final bool everyoneSelection;
  final List<SplitBillShareModel> shares;
  final DateTime createdAt;
  final DateTime updatedAt;

  // For joined queries
  final String? paidByContactName;
  final String? paidByContactAvatar;

  SplitBillModel({
    this.id,
    required this.splitId,
    required this.title,
    this.kind = itemKind,
    required this.amount,
    required this.paidByUser,
    this.paidByContactId,
    required this.date,
    this.note,
    this.splitEqually = true,
    this.everyoneSelection = true,
    this.shares = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
    this.paidByContactName,
    this.paidByContactAvatar,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'split_id': splitId,
      'title': title,
      'kind': kind,
      'amount': amount,
      'paid_by_user': paidByUser ? 1 : 0,
      'paid_by_contact_id': paidByContactId,
      'date': date.toIso8601String(),
      'note': note,
      'split_equally': splitEqually ? 1 : 0,
      'everyone_selection': everyoneSelection ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory SplitBillModel.fromMap(Map<String, dynamic> map) {
    return SplitBillModel(
      id: map['id'] as int?,
      splitId: map['split_id'] as int,
      title: map['title'] as String,
      kind: map['kind'] as String? ?? itemKind,
      amount: (map['amount'] as num).toDouble(),
      paidByUser: ((map['paid_by_user'] as num?)?.toInt() ?? 0) == 1,
      paidByContactId: map['paid_by_contact_id'] as int?,
      date: DateTime.parse(map['date'] as String),
      note: map['note'] as String?,
      splitEqually: ((map['split_equally'] as num?)?.toInt() ?? 1) == 1,
      everyoneSelection:
          ((map['everyone_selection'] as num?)?.toInt() ?? 1) == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      paidByContactName: map['paid_by_contact_name'] as String?,
      paidByContactAvatar: map['paid_by_contact_avatar'] as String?,
    );
  }

  SplitBillModel copyWith({
    int? id,
    int? splitId,
    String? title,
    String? kind,
    double? amount,
    bool? paidByUser,
    int? paidByContactId,
    bool clearPaidByContactId = false,
    DateTime? date,
    String? note,
    bool? splitEqually,
    bool? everyoneSelection,
    List<SplitBillShareModel>? shares,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? paidByContactName,
    String? paidByContactAvatar,
  }) {
    return SplitBillModel(
      id: id ?? this.id,
      splitId: splitId ?? this.splitId,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      amount: amount ?? this.amount,
      paidByUser: paidByUser ?? this.paidByUser,
      paidByContactId: clearPaidByContactId
          ? null
          : (paidByContactId ?? this.paidByContactId),
      date: date ?? this.date,
      note: note ?? this.note,
      splitEqually: splitEqually ?? this.splitEqually,
      everyoneSelection: everyoneSelection ?? this.everyoneSelection,
      shares: shares ?? this.shares,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      paidByContactName: paidByContactName ?? this.paidByContactName,
      paidByContactAvatar: paidByContactAvatar ?? this.paidByContactAvatar,
    );
  }
}

class SplitBillShareModel {
  final int? contactId; // Null means the current user.
  final int amountPaise;

  const SplitBillShareModel({
    required this.contactId,
    required this.amountPaise,
  });

  bool get isUser => contactId == null;
}

class SplitParticipantModel {
  final int? id;
  final int splitId;
  final int contactId;
  final double shareAmount;
  final double expensePaid;
  final double paid;
  final String status; // pending, paid

  // For joined queries
  final String? contactName;
  final String? contactAvatar;

  SplitParticipantModel({
    this.id,
    required this.splitId,
    required this.contactId,
    required this.shareAmount,
    this.expensePaid = 0,
    this.paid = 0,
    required this.status,
    this.contactName,
    this.contactAvatar,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'split_id': splitId,
      'contact_id': contactId,
      'share_amount': shareAmount,
      'expense_paid': expensePaid,
      'paid': paid,
      'status': status,
    };
  }

  double get remainingShareAmount {
    final remaining = shareAmount - expensePaid - paid;
    return remaining <= 0 ? 0 : remaining;
  }

  factory SplitParticipantModel.fromMap(Map<String, dynamic> map) {
    return SplitParticipantModel(
      id: map['id'] as int?,
      splitId: map['split_id'] as int,
      contactId: map['contact_id'] as int,
      shareAmount: (map['share_amount'] as num).toDouble(),
      expensePaid: (map['expense_paid'] as num?)?.toDouble() ?? 0,
      paid: (map['paid'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String,
      contactName: map['contact_name'] as String?,
      contactAvatar: map['contact_avatar'] as String?,
    );
  }

  SplitParticipantModel copyWith({
    int? id,
    int? splitId,
    int? contactId,
    double? shareAmount,
    double? expensePaid,
    double? paid,
    String? status,
    String? contactName,
    String? contactAvatar,
  }) {
    return SplitParticipantModel(
      id: id ?? this.id,
      splitId: splitId ?? this.splitId,
      contactId: contactId ?? this.contactId,
      shareAmount: shareAmount ?? this.shareAmount,
      expensePaid: expensePaid ?? this.expensePaid,
      paid: paid ?? this.paid,
      status: status ?? this.status,
      contactName: contactName ?? this.contactName,
      contactAvatar: contactAvatar ?? this.contactAvatar,
    );
  }
}

/// A fixed transfer required to settle a group expense. A null participant ID
/// denotes the current user.
class SplitObligationModel {
  final int? id;
  final int splitId;
  final int? fromParticipantId;
  final int? toParticipantId;
  final int amountPaise;
  final int paidPaise;
  final int routeOrder;
  final String? fromName;
  final String? toName;

  const SplitObligationModel({
    this.id,
    required this.splitId,
    required this.fromParticipantId,
    required this.toParticipantId,
    required this.amountPaise,
    this.paidPaise = 0,
    this.routeOrder = 0,
    this.fromName,
    this.toName,
  });

  int get remainingPaise => amountPaise - paidPaise;
  bool get affectsUser => fromParticipantId == null || toParticipantId == null;
  bool get userReceives => toParticipantId == null;

  Map<String, dynamic> toMap() => {
    'id': id,
    'split_id': splitId,
    'from_participant_id': fromParticipantId,
    'to_participant_id': toParticipantId,
    'amount_paise': amountPaise,
    'route_order': routeOrder,
  };

  factory SplitObligationModel.fromMap(Map<String, dynamic> map) =>
      SplitObligationModel(
        id: map['id'] as int?,
        splitId: map['split_id'] as int,
        fromParticipantId: map['from_participant_id'] as int?,
        toParticipantId: map['to_participant_id'] as int?,
        amountPaise: (map['amount_paise'] as num).toInt(),
        paidPaise: ((map['paid_paise'] as num?) ?? 0).toInt(),
        routeOrder: ((map['route_order'] as num?) ?? 0).toInt(),
        fromName: map['from_name'] as String?,
        toName: map['to_name'] as String?,
      );

  SplitObligationModel copyWith({
    int? id,
    int? splitId,
    int? fromParticipantId,
    int? toParticipantId,
    int? amountPaise,
    int? paidPaise,
    int? routeOrder,
    String? fromName,
    String? toName,
  }) => SplitObligationModel(
    id: id ?? this.id,
    splitId: splitId ?? this.splitId,
    fromParticipantId: fromParticipantId ?? this.fromParticipantId,
    toParticipantId: toParticipantId ?? this.toParticipantId,
    amountPaise: amountPaise ?? this.amountPaise,
    paidPaise: paidPaise ?? this.paidPaise,
    routeOrder: routeOrder ?? this.routeOrder,
    fromName: fromName ?? this.fromName,
    toName: toName ?? this.toName,
  );
}

class SplitPaymentEventModel {
  final int? id;
  final int obligationId;
  final int amountPaise;
  final String sourceType;
  final int? sourceId;
  final int? reversesEventId;
  final DateTime date;

  const SplitPaymentEventModel({
    this.id,
    required this.obligationId,
    required this.amountPaise,
    required this.sourceType,
    this.sourceId,
    this.reversesEventId,
    required this.date,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'obligation_id': obligationId,
    'amount_paise': amountPaise,
    'source_type': sourceType,
    'source_id': sourceId,
    'reverses_event_id': reversesEventId,
    'date': date.toIso8601String(),
  };

  factory SplitPaymentEventModel.fromMap(Map<String, dynamic> map) =>
      SplitPaymentEventModel(
        id: map['id'] as int?,
        obligationId: map['obligation_id'] as int,
        amountPaise: (map['amount_paise'] as num).toInt(),
        sourceType: map['source_type'] as String,
        sourceId: map['source_id'] as int?,
        reversesEventId: map['reverses_event_id'] as int?,
        date: DateTime.parse(map['date'] as String),
      );
}

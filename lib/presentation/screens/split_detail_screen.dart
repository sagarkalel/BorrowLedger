import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:borrow_ledger/core/constants/app_functions.dart';
import 'package:borrow_ledger/core/constants/app_text_styles.dart';
import 'package:borrow_ledger/core/services/share_message_builder.dart';
import 'package:borrow_ledger/core/utils/split_settlement_calculator.dart';
import 'package:borrow_ledger/core/utils/currency_formatter.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_breakdown.dart';
import 'package:borrow_ledger/core/utils/split_obligation_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/widgets/app_dialog_components.dart';
import 'package:borrow_ledger/presentation/widgets/app_loading_state.dart';
import 'package:borrow_ledger/presentation/widgets/app_list_avatar.dart';
import 'package:borrow_ledger/presentation/widgets/app_pill_badge.dart';
import 'package:borrow_ledger/presentation/widgets/custom_text_field.dart';
import 'package:borrow_ledger/presentation/widgets/delete_split_expense_dialog.dart';
import 'package:borrow_ledger/presentation/screens/add_split_screen.dart';
import 'package:borrow_ledger/presentation/widgets/share_name_prompt.dart';
import 'package:borrow_ledger/presentation/widgets/split_user_share_summary.dart';
import 'package:borrow_ledger/presentation/widgets/split_receipt_share_breakdown.dart';
import 'package:borrow_ledger/presentation/widgets/receipt_attachment_section.dart';
import 'package:borrow_ledger/presentation/widgets/settle_txn_dialog_with_partial_payment.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/split_repository.dart';
import '../cubit/split_cubit.dart';

class _SettlementRouteStep {
  final String fromName;
  final String toName;
  final double amount;

  const _SettlementRouteStep({
    required this.fromName,
    required this.toName,
    required this.amount,
  });
}

typedef _InvoiceBillLayout = ({
  double mainHeight,
  int mainShareCount,
  List<double> continuationHeights,
});

typedef _InvoicePersonLine = ({
  String name,
  String share,
  List<String> details,
  String? inlinePayment,
});

typedef _InvoicePaymentLine = ({
  String direction,
  String amount,
  String? progress,
});

class SplitDetailScreen extends StatefulWidget {
  final int splitId;

  const SplitDetailScreen({super.key, required this.splitId});

  @override
  State<SplitDetailScreen> createState() => _SplitDetailScreenState();
}

class _SplitDetailScreenState extends State<SplitDetailScreen> {
  SplitExpenseModel? _split;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSplit();
  }

  Future<void> _loadSplit() async {
    setState(() => _isLoading = true);
    try {
      final splitRepo = context.read<SplitRepository>();
      final split = await splitRepo.getSplitById(widget.splitId);
      if (mounted) {
        setState(() {
          _split = split;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final tr = AppLocalizations.of(context)!;
        showFailureSnackbar(context, '${tr.failedToLoad}: $e');
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tr = AppLocalizations.of(context)!;

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(tr.splitDetails), elevation: 0),
        body: const AppPageLoadingState(compact: true),
      );
    }

    if (_split == null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr.splitDetails), elevation: 0),
        body: Center(child: Text(tr.splitNotFound)),
      );
    }

    final split = _split!;
    if (split.settlementMode == SplitExpenseModel.edgeLedgerSettlement ||
        split.settlementMode == SplitExpenseModel.reviewRequiredSettlement) {
      return _buildDirectedSettlementScreen(split, isDark, tr);
    }
    final isSettled = split.status == AppConstants.statusSettled;
    final statusColor = AppTheme.getStatusColor(split.status);
    final participants = split.participants ?? [];

    final settlements = SplitSettlementCalculator.calculate(
      split,
      participants,
      userName: tr.you,
      unknownName: tr.unknown,
    );
    final fullyPendingParticipants = settlements
        .where((s) => s.remainingAmount > 0 && s.participant.paid == 0)
        .toList();

    final partiallyPaidParticipants = settlements
        .where((s) => s.remainingAmount > 0 && s.participant.paid > 0)
        .toList();

    final paidParticipants = settlements
        .where((s) => s.remainingAmount <= 0)
        .toList();

    final totalPendingCount =
        fullyPendingParticipants.length + partiallyPaidParticipants.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr.splitDetails),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: tr.editSplitExpense,
            onPressed: _openEdit,
          ),
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: tr.share,
            onPressed: _shareSplitInvoice,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSplit,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header: Title, Status, Date in one compact card
                    _buildHeaderCard(split, statusColor, isSettled, isDark),
                    const SizedBox(height: 8),

                    // Financial summary card (compact version)
                    _buildFinancialSummaryCard(split, participants),
                    const SizedBox(height: 8),
                    ReceiptAttachmentSection(
                      ownerType: ReceiptAttachmentOwnerType.split,
                      ownerId: split.id,
                    ),

                    if (_billsForDisplay(split, participants).isNotEmpty) ...[
                      _buildBillsCard(split, participants, isDark),
                      const SizedBox(height: 8),
                    ],
                    if (_hasReceiptAdjustments(split)) ...[
                      _buildReceiptBreakdown(split),
                      const SizedBox(height: 8),
                    ],

                    if (participants.length >= 2 &&
                        (isSettled ||
                            (totalPendingCount > 0 &&
                                split.settlementRouteMode ==
                                    AppConstants.splitRouteMediator))) ...[
                      _buildSettlementRouteCard(
                        split,
                        participants,
                        isDark,
                        isSettled: isSettled,
                      ),
                      const SizedBox(height: 8),
                    ],

                    // Participants header with count
                    _buildParticipantsHeader(
                      participants.length,
                      totalPendingCount,
                      isDark,
                    ),
                  ],
                ),
              ),
            ),

            // Pending settlements section
            if (fullyPendingParticipants.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 12, 4),
                  child: Text(
                    tr.pendingSettlements,
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey[500] : Colors.grey[600],
                      fontSize: 11,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final settlement = fullyPendingParticipants[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _buildCompactParticipantCard(
                        settlement,
                        isDark,
                        onMarkPaid: () =>
                            _showSettleParticipantDialog(settlement),
                      ),
                    );
                  }, childCount: fullyPendingParticipants.length),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 4)),
            ],

            // Partially settled participants
            if (partiallyPaidParticipants.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 12, 4),
                  child: Text(
                    tr.partiallySettled,
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey[500] : Colors.grey[600],
                      fontSize: 11,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final settlement = partiallyPaidParticipants[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _buildCompactParticipantCard(
                        settlement,
                        isDark,
                        onMarkPaid: () =>
                            _showSettleParticipantDialog(settlement),
                      ),
                    );
                  }, childCount: partiallyPaidParticipants.length),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 4)),
            ],

            // Settled or no-action participants
            if (paidParticipants.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 12, 4),
                  child: Text(
                    tr.settledOrNoAction,
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey[500] : Colors.grey[600],
                      fontSize: 11,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final settlement = paidParticipants[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _buildCompactParticipantCard(settlement, isDark),
                    );
                  }, childCount: paidParticipants.length),
                ),
              ),
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            // Bottom action button
            if (!isSettled)
              SliverToBoxAdapter(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: FilledButton.icon(
                    onPressed: _showSettleConfirmation,
                    icon: const Icon(Icons.fact_check_rounded, size: 20),
                    label: Text(tr.reviewAndSettleSplit),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.warningColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
            // Delete button
            SliverToBoxAdapter(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: OutlinedButton.icon(
                  onPressed: _showDeleteConfirmation,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(tr.deleteSplitExpense),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.error,
                    side: BorderSide(color: AppTheme.error),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: kToolbarHeight)),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectedSettlementScreen(
    SplitExpenseModel split,
    bool isDark,
    AppLocalizations tr,
  ) {
    final review =
        split.settlementMode == SplitExpenseModel.reviewRequiredSettlement;
    final participants = split.participants ?? <SplitParticipantModel>[];
    final obligations = split.obligations ?? <SplitObligationModel>[];
    final names = {
      for (final p in participants) p.id: p.contactName ?? tr.unknown,
    };
    String name(int? id) => id == null ? tr.you : (names[id] ?? tr.unknown);
    final expected = SplitObligationCalculator.totalExpected(obligations);
    final paid = SplitObligationCalculator.totalPaid(obligations);
    final collections = <int?, List<int>>{};
    for (final obligation in obligations) {
      final amounts = collections.putIfAbsent(
        obligation.toParticipantId,
        () => [0, 0],
      );
      amounts[0] += obligation.paidPaise;
      amounts[1] += obligation.amountPaise;
    }
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr.splitDetails),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: tr.editSplitExpense,
            onPressed: _openEdit,
          ),
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: tr.share,
            onPressed: _shareSplitInvoice,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSplit,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 72),
          children: [
            _buildHeaderCard(
              split,
              AppTheme.getStatusColor(split.status),
              split.status == AppConstants.statusSettled,
              isDark,
            ),
            const SizedBox(height: 8),
            if (!review) _buildFinancialSummaryCard(split, participants),
            ReceiptAttachmentSection(
              ownerType: ReceiptAttachmentOwnerType.split,
              ownerId: split.id,
            ),
            if (_billsForDisplay(split, participants).isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildBillsCard(split, participants, isDark),
            ],
            if (_hasReceiptAdjustments(split)) ...[
              const SizedBox(height: 8),
              _buildReceiptBreakdown(split),
            ],
            const SizedBox(height: 12),
            if (review)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Needs review. Confirm who paid whom before settling this expense.',
                        style: TextStyle(color: colorScheme.error),
                      ),
                      const SizedBox(height: 8),
                      ...participants.map(
                        (participant) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '${participant.contactName ?? tr.unknown}: '
                            'share ${_money(participant.shareAmount)}, '
                            'bill paid ${_money(participant.expensePaid)}, '
                            'recorded settled ${_money(participant.paid)}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => _showSettlementReview(split),
                        child: const Text('Review recorded payments'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              Text(
                'Settlement progress  ${_money(paid / 100)} / ${_money(expected / 100)}',
                style: AppTextStyles.body2.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              LinearProgressIndicator(
                value: expected == 0 ? 1 : paid / expected,
              ),
              if (collections.isNotEmpty) ...[
                const SizedBox(height: 9),
                Text(
                  'Collected by',
                  style: AppTextStyles.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                ...collections.entries.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '${name(entry.key)}: ${_money(entry.value[0] / 100)} / '
                      '${_money(entry.value[1] / 100)}',
                      style: AppTextStyles.caption,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Who pays whom',
                style: AppTextStyles.body2.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              ...obligations.map((obligation) {
                final remaining = obligation.remainingPaise;
                final from = name(obligation.fromParticipantId);
                final to = name(obligation.toParticipantId);
                return Card(
                  margin: const EdgeInsets.only(bottom: 5),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: '$from → $to',
                                child: Text(
                                  '$from → $to',
                                  semanticsLabel: '$from → $to',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.body2.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  minHeight: 4,
                                  value: obligation.amountPaise == 0
                                      ? 1
                                      : (obligation.paidPaise /
                                                obligation.amountPaise)
                                            .clamp(0.0, 1.0),
                                  backgroundColor:
                                      colorScheme.surfaceContainerHighest,
                                  color: remaining == 0
                                      ? AppTheme.success
                                      : colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      remaining == 0
                                          ? '${tr.settledBadge} • ${tr.paid}: '
                                                '${_money(obligation.amountPaise / 100)}'
                                          : obligation.paidPaise == 0
                                          ? '${tr.remaining}: ${_money(remaining / 100)}'
                                          : '${tr.paid}: '
                                                '${_money(obligation.paidPaise / 100)} • '
                                                '${tr.remaining}: ${_money(remaining / 100)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.caption.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  if (obligation.paidPaise > 0)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(4),
                                      onTap: () =>
                                          _showObligationHistory(obligation),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          'Payment history',
                                          maxLines: 1,
                                          softWrap: false,
                                          style: AppTextStyles.caption.copyWith(
                                            color: colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (remaining > 0)
                          IconButton.filledTonal(
                            tooltip: tr.settleObligation,
                            onPressed: () => _showObligationPaymentDialog(
                              obligation,
                              from,
                              to,
                            ),
                            icon: const Icon(Icons.payments_outlined, size: 20),
                            // icon: Text(tr.settleObligation),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Icon(
                              Icons.check_circle,
                              color: AppTheme.success,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
              ...participants
                  .where(
                    (participant) => !obligations.any(
                      (obligation) =>
                          obligation.fromParticipantId == participant.id,
                    ),
                  )
                  .map(
                    (participant) => Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 8,
                      ),
                      child: Text(
                        '${participant.contactName ?? tr.unknown} • No payment needed',
                        style: AppTextStyles.caption.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              if (obligations.every(
                (obligation) => obligation.fromParticipantId != null,
              ))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 8,
                  ),
                  child: Text(
                    '${tr.you} • No payment needed',
                    style: AppTextStyles.caption.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (obligations.any(
                (obligation) => obligation.remainingPaise > 0,
              )) ...[
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () =>
                      _showDirectedBulkConfirmation(obligations, name),
                  child: Text(tr.settleAllRemainingTransfers),
                ),
              ],
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _showDeleteConfirmation,
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(tr.deleteSplitExpense),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showObligationPaymentDialog(
    SplitObligationModel obligation,
    String from,
    String to,
  ) async {
    final recorded = await showDialog<bool>(
      context: context,
      builder: (_) => _ObligationPaymentDialog(
        obligation: obligation,
        from: from,
        to: to,
        repository: context.read<SplitRepository>(),
      ),
    );
    if (recorded == true && mounted) await _loadSplit();
  }

  Future<void> _showObligationHistory(SplitObligationModel obligation) async {
    final repository = context.read<SplitRepository>();
    final events = await repository.getObligationPaymentEvents(obligation.id!);
    if (!mounted) return;
    final reversedIds = events
        .map((event) => event.reversesEventId)
        .whereType<int>()
        .toSet();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Payment history'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: events
                .map(
                  (event) => ListTile(
                    dense: true,
                    title: Text(
                      '${event.amountPaise < 0 ? 'Reversed ' : ''}'
                      '${_money(event.amountPaise.abs() / 100)}',
                    ),
                    subtitle: Text(
                      '${DateFormat('dd MMM yyyy, hh:mm a').format(event.date)}'
                      ' • ${event.sourceType}',
                    ),
                    trailing:
                        event.amountPaise > 0 &&
                            !reversedIds.contains(event.id) &&
                            [
                              'group_detail',
                              'group_bulk_confirmed',
                              'legacy_review_manual',
                            ].contains(event.sourceType)
                        ? TextButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              _showReversePaymentDialog(event);
                            },
                            child: const Text('Correct'),
                          )
                        : null,
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context)!.close),
          ),
        ],
      ),
    );
  }

  Future<void> _showSettlementReview(SplitExpenseModel split) async {
    final repository = context.read<SplitRepository>();
    final participants = split.participants ?? <SplitParticipantModel>[];
    late final List<SplitObligationModel> routes;
    late final List<SplitReviewEffect> effects;
    try {
      routes = SplitObligationCalculator.build(split, participants);
      effects = await repository.getReviewEffects(split.id!);
    } catch (e) {
      if (mounted) {
        showFailureSnackbar(context, 'Cannot review this expense: $e');
      }
      return;
    }
    if (!mounted) return;
    final names = {
      for (final participant in participants)
        participant.id: participant.contactName ?? 'Unknown',
    };
    final contacts = {
      for (final participant in participants)
        participant.id: participant.contactId,
    };
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _SettlementReviewDialog(
        splitId: split.id!,
        participants: participants,
        routes: routes,
        effects: effects,
        names: names,
        contacts: contacts,
        repository: repository,
      ),
    );
    if (result == true && mounted) await _loadSplit();
  }

  void _showReversePaymentDialog(SplitPaymentEventModel event) {
    final reason = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Correct recorded payment'),
        content: TextField(
          controller: reason,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Reason for correction'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () async {
              if (reason.text.trim().isEmpty) {
                showFailureSnackbar(
                  context,
                  'Enter a reason for the correction.',
                );
                return;
              }
              try {
                await context.read<SplitRepository>().reverseGroupPaymentEvent(
                  event.id!,
                  reason.text.trim(),
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) await _loadSplit();
              } catch (e) {
                if (mounted) showFailureSnackbar(context, '$e');
              }
            },
            child: const Text('Reverse payment'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDirectedBulkConfirmation(
    List<SplitObligationModel> obligations,
    String Function(int?) name,
  ) async {
    final pending = obligations
        .where((item) => item.remainingPaise > 0)
        .toList();
    if (pending.isEmpty) return;
    final expectedRemaining = {
      for (final item in pending) item.id!: item.remainingPaise,
    };
    final transferLabels = pending
        .map(
          (item) =>
              '${name(item.fromParticipantId)} → ${name(item.toParticipantId)}: '
              '${_money(item.remainingPaise / 100)}',
        )
        .toList();
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _DirectedBulkSettlementDialog(
        splitId: _split!.id!,
        repository: context.read<SplitRepository>(),
        expectedRemainingPaiseByObligation: expectedRemaining,
        transferLabels: transferLabels,
      ),
    );
    if (result == true && mounted) await _loadSplit();
  }

  // Compact header card with title, status, and date
  Widget _buildHeaderCard(
    SplitExpenseModel split,
    Color statusColor,
    bool isSettled,
    bool isDark,
  ) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppListAvatar(
                  label: split.title,
                  centerIcon: Icons.pie_chart_rounded,
                  indicatorIcon: Icons.group_rounded,
                  indicatorColor: colorScheme.secondary,
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        split.title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _invoiceDate(split.date),
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppPillBadge(
                  label:
                      split.settlementMode ==
                          SplitExpenseModel.reviewRequiredSettlement
                      ? 'Needs review'
                      : (isSettled ? tr.settledBadge : tr.pendingBadge),
                  icon:
                      split.settlementMode ==
                          SplitExpenseModel.reviewRequiredSettlement
                      ? Icons.warning_amber_rounded
                      : (isSettled ? Icons.check_circle : Icons.schedule),
                  color:
                      split.settlementMode ==
                          SplitExpenseModel.reviewRequiredSettlement
                      ? colorScheme.error
                      : statusColor,
                  fontSize: 10,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
              ],
            ),
            if (split.description != null && split.description!.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                split.description!,
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Compact financial summary card
  Widget _buildFinancialSummaryCard(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
  ) {
    final userShare = SplitSettlementCalculator.userShare(split, participants);
    final assignedToOthers = participants.fold<double>(
      0,
      (sum, participant) => sum + participant.shareAmount,
    );
    final obligations = split.obligations ?? <SplitObligationModel>[];
    final edgeLedger =
        split.settlementMode == SplitExpenseModel.edgeLedgerSettlement;
    final balance = edgeLedger
        ? SplitObligationCalculator.userBalance(obligations) / 100
        : SplitSettlementCalculator.userBalance(split, participants);
    final isPositive = balance > 0;
    final isSettled = split.status == AppConstants.statusSettled;
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final balanceColor = isPositive
        ? AppTheme.successColor
        : AppTheme.warningColor;

    final collectionProgress = SplitSettlementCalculator.collectionProgress(
      split,
      participants,
    );
    final totalReceived = edgeLedger
        ? SplitObligationCalculator.totalPaid(obligations) / 100
        : collectionProgress.totalPaid;
    final totalExpected = edgeLedger
        ? SplitObligationCalculator.totalExpected(obligations) / 100
        : collectionProgress.totalExpected;
    final progress = edgeLedger
        ? (totalExpected == 0 ? 1.0 : totalReceived / totalExpected)
        : collectionProgress.fraction;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Column(
          children: [
            Row(
              children: [
                AppListAvatar(
                  label: tr.totalAmount,
                  centerIcon: Icons.account_balance_wallet_rounded,
                  indicatorIcon: Icons.currency_rupee_rounded,
                  indicatorColor: colorScheme.secondary,
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.totalAmount,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _money(split.totalAmount),
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSurface,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SplitUserShareSummary(
              title: tr.yourShare,
              amount: _money(userShare),
              subtitle: tr.yourCalculatedShareHelp(
                _money(split.totalAmount),
                _money(assignedToOthers),
              ),
              color: colorScheme.secondary,
              secondaryLabel: tr.youPaid,
              secondaryValue: _money(split.paidByUser),
            ),
            if (!isSettled && (!edgeLedger || balance.abs() >= 0.005)) ...[
              const SizedBox(height: 6),
              AppDialogNotice(
                color: balanceColor,
                child: Row(
                  children: [
                    Icon(
                      isPositive ? Icons.call_received : Icons.call_made,
                      color: balanceColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPositive ? tr.toReceive : tr.toPay,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _money(balance.abs()),
                            style: TextStyle(
                              fontSize: 18,
                              color: balanceColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isPositive ? Icons.trending_up : Icons.trending_down,
                      color: balanceColor,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ],
            if (participants.isNotEmpty && !isSettled && !edgeLedger) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.hourglass_bottom_rounded,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}% ${tr.collectionProgress}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_money(totalReceived)}/${_money(totalExpected)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: colorScheme.outline.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation<Color>(balanceColor),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  SplitBillModel? _gstBill(SplitExpenseModel split) =>
      (split.bills ?? const <SplitBillModel>[])
          .where((bill) => bill.kind == SplitBillModel.gstKind)
          .firstOrNull;

  bool _hasReceiptAdjustments(SplitExpenseModel split) =>
      split.discountAmountPaise > 0 || _gstBill(split) != null;

  Widget _buildReceiptBreakdown(SplitExpenseModel split) {
    final tr = AppLocalizations.of(context)!;
    final participants = split.participants ?? const <SplitParticipantModel>[];
    final breakdown = SplitReceiptBreakdown.fromReceipt(
      split,
      split.bills ?? const <SplitBillModel>[],
      participants,
    );
    final subtotal = (split.bills ?? const <SplitBillModel>[])
        .where((bill) => bill.kind != SplitBillModel.gstKind)
        .fold<double>(0, (sum, bill) => sum + bill.amount);
    final gst = _gstBill(split)?.amount ?? 0;
    Widget row(String label, String amount, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold ? const TextStyle(fontWeight: FontWeight.w800) : null,
            ),
          ),
          Text(
            amount,
            style: bold ? const TextStyle(fontWeight: FontWeight.w800) : null,
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            row(tr.billsTotal, _money(subtotal)),
            if (split.discountAmountPaise > 0)
              row(
                tr.discountAmount,
                '-${_money(split.discountAmountPaise / 100)}',
              ),
            if (gst > 0) row(tr.gstAmount, _money(gst)),
            const Divider(height: 10),
            row(tr.totalAmount, _money(split.totalAmount), bold: true),
            if (breakdown != null)
              SplitReceiptShareBreakdown(
                rows: breakdown,
                participantNames: {
                  for (final person in participants)
                    person.contactId: person.contactName ?? tr.unknown,
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBillsCard(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
    bool isDark,
  ) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final bills = _billsForDisplay(split, participants);
    final billsTotal = bills.fold<double>(0, (sum, bill) => sum + bill.amount);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colorScheme.secondary.withValues(
                      alpha: isDark ? 0.18 : 0.11,
                    ),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.receipt_long_rounded,
                    color: colorScheme.secondary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    tr.splitBills,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                AppPillBadge(
                  label: CurrencyFormatter.format(billsTotal),
                  color: colorScheme.secondary,
                  fontSize: 10,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: bills.length,
              separatorBuilder: (context, index) => Divider(
                height: 12,
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
              itemBuilder: (context, index) {
                final bill = bills[index];
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bill.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            bill.shares.isEmpty
                                ? tr.shareDetailsNotRecorded
                                : '${tr.splitAmong}: ${_billShareSummary(bill, participants, tr.you)}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: bill.shares.isEmpty
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color: bill.shares.isEmpty
                                  ? colorScheme.onSurfaceVariant
                                  : colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              if (!bill.paidByUser &&
                                  bill.paidByContactAvatar?.trim().isNotEmpty ==
                                      true) ...[
                                AppListAvatar(
                                  label: _billPayerName(
                                    bill,
                                    tr.you,
                                    tr.unknown,
                                  ),
                                  avatar: bill.paidByContactAvatar,
                                  size: 20,
                                ),
                                const SizedBox(width: 5),
                              ],
                              Expanded(
                                child: Text(
                                  '${tr.paidBy}: ${_billPayerName(bill, tr.you, tr.unknown)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_hasDistinctBillDate(bill.date, split.date)) ...[
                            const SizedBox(height: 2),
                            Text(
                              _invoiceDate(bill.date),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _money(bill.amount),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettlementRouteCard(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
    bool isDark, {
    required bool isSettled,
  }) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final mediatorName = _routeMediatorName(split, participants, tr);
    final isMediatorRoute =
        split.settlementRouteMode == AppConstants.splitRouteMediator;
    final routeSteps = _buildRouteSteps(
      split,
      participants,
      tr,
      ignoreSettledPayments: isSettled,
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppTheme.splitColor.withValues(
                      alpha: isDark ? 0.18 : 0.11,
                    ),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.route_rounded,
                    color: AppTheme.splitColor,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.settlementRoute,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        isSettled
                            ? tr.settlementRouteCompleted
                            : isMediatorRoute
                            ? tr.routeThroughTrustedPerson
                            : tr.optimizedRoute,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppDialogNotice(
              color: AppTheme.splitColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppTheme.splitColor,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          isMediatorRoute
                              ? '${tr.settleViaPerson}: $mediatorName'
                              : tr.optimizedRoute,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...routeSteps.map(_buildSettlementRouteStepRow),
                  if (routeSteps.isEmpty)
                    Text(
                      tr.allSettlementsAlreadyComplete,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 7),
                  Text(
                    isSettled ? tr.settlementRouteCompleted : tr.routePlanOnly,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.25,
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettlementRouteStepRow(_SettlementRouteStep step) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              step.fromName,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 15,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: Text(
              step.toName,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _money(step.amount),
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.splitColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  String _routeMediatorName(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
    AppLocalizations tr,
  ) {
    final mediatorContactId = split.settlementMediatorContactId;
    if (mediatorContactId == null) return tr.you;

    for (final participant in participants) {
      if (participant.contactId == mediatorContactId) {
        return participant.contactName ?? tr.unknown;
      }
    }
    return tr.unknown;
  }

  List<SplitBillModel> _billsForDisplay(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
  ) {
    final bills = split.bills ?? const <SplitBillModel>[];
    if (bills.isNotEmpty) {
      return bills
          .where((bill) => bill.kind != SplitBillModel.gstKind)
          .toList();
    }

    final fallbackBills = <SplitBillModel>[];
    if (split.paidByUser > SplitSettlementCalculator.tolerance) {
      fallbackBills.add(
        SplitBillModel(
          splitId: split.id ?? 0,
          title: split.title,
          amount: split.paidByUser,
          paidByUser: true,
          date: split.date,
          note: split.description,
          createdAt: split.createdAt,
          updatedAt: split.updatedAt,
        ),
      );
    }

    for (final participant in participants) {
      if (participant.expensePaid <= SplitSettlementCalculator.tolerance) {
        continue;
      }
      fallbackBills.add(
        SplitBillModel(
          splitId: split.id ?? 0,
          title: split.title,
          amount: participant.expensePaid,
          paidByUser: false,
          paidByContactId: participant.contactId,
          date: split.date,
          note: split.description,
          createdAt: split.createdAt,
          updatedAt: split.updatedAt,
          paidByContactName: participant.contactName,
          paidByContactAvatar: participant.contactAvatar,
        ),
      );
    }

    if (fallbackBills.isEmpty &&
        split.totalAmount > SplitSettlementCalculator.tolerance) {
      fallbackBills.add(
        SplitBillModel(
          splitId: split.id ?? 0,
          title: split.title,
          amount: split.totalAmount,
          paidByUser: true,
          date: split.date,
          note: split.description,
          createdAt: split.createdAt,
          updatedAt: split.updatedAt,
        ),
      );
    }

    return fallbackBills;
  }

  String _billShareSummary(
    SplitBillModel bill,
    List<SplitParticipantModel> participants,
    String userName,
  ) {
    final names = {
      for (final p in participants) p.contactId: p.contactName ?? '?',
    };
    return bill.shares
        .map((share) {
          final name = share.contactId == null
              ? userName
              : (names[share.contactId] ?? '?');
          return '$name ${CurrencyFormatter.format(SplitBillAllocation.toRupees(share.amountPaise))}';
        })
        .join(' • ');
  }

  String _billPayerName(
    SplitBillModel bill,
    String userName,
    String unknownName,
  ) {
    if (bill.paidByUser) return userName;
    final payerName = bill.paidByContactName?.trim();
    if (payerName == null || payerName.isEmpty) return unknownName;
    return payerName;
  }

  List<_SettlementRouteStep> _buildRouteSteps(
    SplitExpenseModel split,
    List<SplitParticipantModel> participants,
    AppLocalizations tr, {
    bool ignoreSettledPayments = false,
    String? userName,
  }) {
    if (split.settlementMode == SplitExpenseModel.edgeLedgerSettlement) {
      final participantsById = {for (final p in participants) p.id: p};
      String name(int? id) => id == null
          ? (userName ?? tr.you)
          : (participantsById[id]?.contactName ?? tr.unknown);
      return (split.obligations ?? <SplitObligationModel>[])
          .where(
            (obligation) =>
                (ignoreSettledPayments
                    ? obligation.amountPaise
                    : obligation.remainingPaise) >
                0,
          )
          .map(
            (obligation) => _SettlementRouteStep(
              fromName: name(obligation.fromParticipantId),
              toName: name(obligation.toParticipantId),
              amount:
                  (ignoreSettledPayments
                      ? obligation.amountPaise
                      : obligation.remainingPaise) /
                  100,
            ),
          )
          .toList();
    }
    final totalsByRoute = <String, _SettlementRouteStep>{};
    final routeParticipants = ignoreSettledPayments
        ? participants
              .map(
                (participant) => participant.copyWith(
                  paid: 0,
                  status: AppConstants.statusPending,
                ),
              )
              .toList()
        : participants;

    void addStep(String fromName, String toName, double amount) {
      if (amount <= SplitSettlementCalculator.tolerance || fromName == toName) {
        return;
      }

      final key = '$fromName->$toName';
      final existing = totalsByRoute[key];
      totalsByRoute[key] = _SettlementRouteStep(
        fromName: fromName,
        toName: toName,
        amount: (existing?.amount ?? 0) + amount,
      );
    }

    final routeEntries = SplitSettlementCalculator.calculateRouteEntries(
      split,
      routeParticipants,
      userName: userName ?? tr.you,
      unknownName: tr.unknown,
    );

    for (final routeEntry in routeEntries) {
      final amount = routeEntry.amount;
      if (amount <= SplitSettlementCalculator.tolerance) continue;
      addStep(routeEntry.from.name, routeEntry.to.name, amount);
    }

    final steps = totalsByRoute.values.toList()
      ..sort((a, b) {
        final fromCompare = a.fromName.compareTo(b.fromName);
        if (fromCompare != 0) return fromCompare;
        return a.toName.compareTo(b.toName);
      });
    return steps;
  }

  // Compact participants header
  Widget _buildParticipantsHeader(int total, int pending, bool isDark) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              tr.participants,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 6),
            AppPillBadge(
              label: '$total',
              color: colorScheme.secondary,
              fontSize: 11,
            ),
          ],
        ),
        if (pending > 0)
          AppPillBadge(
            label: '$pending ${tr.pending}',
            icon: Icons.schedule_rounded,
            color: AppTheme.warning,
            fontSize: 10,
          ),
      ],
    );
  }

  // Compact participant card
  Widget _buildCompactParticipantCard(
    SplitSettlementResult settlement,
    bool isDark, {
    VoidCallback? onMarkPaid,
  }) {
    final participant = settlement.participant;
    final remaining = settlement.remainingAmount;
    final isPaid = remaining <= 0;
    final isPartiallyPaid = participant.paid > 0 && remaining > 0;
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final actionColor = settlement.userReceives
        ? AppTheme.moneyInColor
        : AppTheme.moneyOutColor;
    final actionIcon = settlement.userReceives
        ? Icons.call_received_rounded
        : Icons.call_made_rounded;
    final actionLabel = settlement.userReceives ? tr.markReceived : tr.markPaid;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Column(
          children: [
            Row(
              children: [
                AppListAvatar(
                  label: participant.contactName ?? tr.unknown,
                  avatar: participant.contactAvatar,
                  indicatorIcon: isPaid
                      ? Icons.check_rounded
                      : Icons.currency_rupee_rounded,
                  indicatorColor: isPaid
                      ? AppTheme.success
                      : isPartiallyPaid
                      ? AppTheme.warning
                      : colorScheme.secondary,
                  size: 38,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        participant.contactName ?? tr.unknown,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: colorScheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _participantSubtitle(settlement, tr.shareAmount),
                        style: AppTextStyles.caption.copyWith(
                          color: isPartiallyPaid
                              ? actionColor
                              : colorScheme.onSurfaceVariant,
                          fontSize: 11,
                          fontWeight: isPartiallyPaid
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isPaid)
                  AppPillBadge(
                    label: settlement.totalAmount > 0
                        ? tr.settledBadge
                        : tr.noActionBadge,
                    icon: Icons.check_circle,
                    color: AppTheme.success,
                    fontSize: 10,
                  )
                else
                  Text(
                    _money(remaining),
                    style: AppTextStyles.body2.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isPartiallyPaid ? AppTheme.warning : actionColor,
                    ),
                  ),
              ],
            ),
            if (!isPaid && remaining != 0.0) ...[
              const SizedBox(height: 7),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: onMarkPaid,
                  icon: Icon(actionIcon, size: 14),
                  label: Text(isPartiallyPaid ? tr.addMore : actionLabel),
                  style: FilledButton.styleFrom(
                    backgroundColor: actionColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _participantSubtitle(
    SplitSettlementResult settlement,
    String shareLabel,
  ) {
    final participant = settlement.participant;
    final remaining = settlement.remainingAmount;
    if (remaining > 0) {
      if (participant.paid > 0) {
        return AppLocalizations.of(
          context,
        )!.settledAmountLeft(_money(participant.paid), _money(remaining));
      }
      if (settlement.participantOwes) {
        return AppLocalizations.of(
          context,
        )!.owesCounterparty(settlement.counterpartyName, _money(remaining));
      }
      return AppLocalizations.of(context)!.youOwePerson(
        participant.contactName ?? AppLocalizations.of(context)!.unknown,
        _money(remaining),
      );
    }

    if (participant.expensePaid > 0) {
      return '$shareLabel: ${_money(participant.shareAmount)} • ${AppLocalizations.of(context)!.paidDuringBill} ${_money(participant.expensePaid)}';
    }

    return '$shareLabel: ${_money(participant.shareAmount)}';
  }

  void _showSettleParticipantDialog(SplitSettlementResult settlement) {
    final participant = settlement.participant;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final formKey = GlobalKey<FormState>();
    final amountController = TextEditingController();
    final remaining = settlement.remainingAmount;
    bool isFullAmount = true;
    final tr = AppLocalizations.of(context)!;
    final userReceives = settlement.userReceives;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final color = userReceives
              ? AppTheme.moneyInColor
              : AppTheme.moneyOutColor;
          final title = userReceives ? tr.markAsReceived : tr.markAsPaid;
          final amountLabel = userReceives ? tr.amountReceived : tr.amountPaid;
          final remainingText = _money(remaining);
          final directionText = settlement.participantOwes
              ? tr.personOwesCounterparty(
                  participant.contactName ?? tr.unknown,
                  settlement.counterpartyName,
                  remainingText,
                )
              : tr.youOwePerson(
                  participant.contactName ?? tr.unknown,
                  remainingText,
                );

          return AppDialogShell(
            icon: AppDialogIcon(
              icon: Icons.account_balance_wallet_rounded,
              color: color,
            ),
            title: title,
            content: [
              Text(
                directionText,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              AppDialogNotice(
                color: color,
                child: Column(
                  children: [
                    _buildDialogAmountRow(
                      tr.shareAmount,
                      _money(participant.shareAmount),
                    ),
                    if (participant.expensePaid > 0) ...[
                      const SizedBox(height: 6),
                      _buildDialogAmountRow(
                        tr.paidDuringBill,
                        _money(participant.expensePaid),
                      ),
                    ],
                    if (participant.paid > 0) ...[
                      const SizedBox(height: 6),
                      _buildDialogAmountRow(
                        tr.alreadyPaid,
                        _money(participant.paid),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Divider(color: color.withValues(alpha: 0.22), height: 1),
                    const SizedBox(height: 8),
                    _buildDialogAmountRow(
                      tr.remaining,
                      _money(remaining),
                      color: color,
                      isStrong: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Amount type selector
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.09 : 0.06,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildAmountTypeButton(
                        label: tr.fullAmount,
                        icon: Icons.account_balance_wallet_rounded,
                        isSelected: isFullAmount,
                        onTap: () => setDialogState(() {
                          isFullAmount = true;
                          amountController.clear();
                        }),
                        color: color,
                        isDark: isDark,
                      ),
                    ),
                    Expanded(
                      child: _buildAmountTypeButton(
                        label: tr.partial,
                        icon: Icons.payments_rounded,
                        isSelected: !isFullAmount,
                        onTap: () => setDialogState(() {
                          isFullAmount = false;
                        }),
                        color: color,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isFullAmount) ...[
                      CustomTextField(
                        controller: amountController,
                        labelText: amountLabel,
                        prefixText: '₹ ',
                        hintText: '0.00',
                        prefixIcon: Icons.payments_rounded,
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            amountController.clear();
                          },
                        ),
                        isDense: true,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d+\.?\d{0,2}'),
                          ),
                        ],
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return tr.pleaseEnterAmount;
                          }
                          final amount = double.tryParse(value);
                          if (amount == null || amount <= 0) {
                            return tr.pleaseEnterValidAmount;
                          }
                          if (amount > remaining) {
                            return '${tr.amountCanNotExceed} ${_money(remaining)}';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),

                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [0.25, 0.5, 0.75, 1.0].map((percent) {
                          final amount = remaining * percent;
                          final percentage = (percent * 100).toInt();
                          return ActionChip(
                            label: Text('$percentage%  ${_money(amount)}'),
                            onPressed: () => amountController.text = amount
                                .toStringAsFixed(2),
                            visualDensity: VisualDensity.compact,
                            labelStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                            backgroundColor: color.withValues(alpha: 0.09),
                            side: BorderSide(
                              color: color.withValues(alpha: 0.18),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),

              AppDialogNotice(
                color: Theme.of(context).colorScheme.secondary,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isFullAmount
                            ? userReceives
                                  ? tr.fullRemainingAmountWillBeMarkedAsReceived
                                  : tr.fullRemainingAmountWillBeMarkedAsPaid
                            : userReceives
                            ? tr.onlyEnteredAmountWillBeMarkedAsReceived
                            : tr.onlyEnteredAmountWillBeMarkedAsPaid,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            actions: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(tr.cancel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    double amountReceived;

                    if (isFullAmount) {
                      amountReceived = remaining;
                    } else {
                      if (!formKey.currentState!.validate()) {
                        return;
                      }
                      amountReceived = double.parse(amountController.text);
                    }

                    final newPaidAmount = participant.paid + amountReceived;

                    Navigator.pop(dialogContext);

                    await context.read<SplitCubit>().markParticipantAsPaid(
                      participant.id!,
                      newPaidAmount,
                    );

                    if (mounted) {
                      await _loadSplit();
                    }
                  },
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: Text(isFullAmount ? tr.markFull : tr.markPartial),
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDialogAmountRow(
    String label,
    String value, {
    Color? color,
    bool isStrong = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final valueColor = color ?? colorScheme.onSurface;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              fontWeight: isStrong ? FontWeight.w700 : FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: isStrong ? 15 : 13,
            color: valueColor,
            fontWeight: isStrong ? FontWeight.w800 : FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildPendingSettlementPreview(
    SplitSettlementResult settlement,
    AppLocalizations tr,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final participantName = settlement.participant.contactName ?? tr.unknown;
    final amount = _money(settlement.remainingAmount);
    final text = settlement.participantOwes
        ? tr.personOwesCounterparty(
            participantName,
            settlement.counterpartyName,
            amount,
          )
        : tr.youOwePerson(participantName, amount);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            settlement.userReceives
                ? Icons.call_received_rounded
                : Icons.call_made_rounded,
            size: 15,
            color: AppTheme.warningColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                height: 1.25,
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmountTypeButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required Color color,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.grey[400] : Colors.grey[700]),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.grey[400] : Colors.grey[700]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSettleConfirmation() {
    final participants = _split?.participants ?? [];

    final tr = AppLocalizations.of(context)!;
    final settlements = _split == null
        ? <SplitSettlementResult>[]
        : SplitSettlementCalculator.calculate(
            _split!,
            participants,
            unknownName: tr.unknown,
          );

    final allPaid = settlements.every((s) => s.remainingAmount <= 0);

    final pendingSettlements = settlements
        .where((s) => s.remainingAmount > 0)
        .toList();
    final pendingCount = pendingSettlements.length;

    final totalPending = pendingSettlements.fold<double>(
      0,
      (sum, s) => sum + s.remainingAmount,
    );

    if (!allPaid) {
      showDialog(
        context: context,
        builder: (dialogContext) => AppDialogShell(
          icon: const AppDialogIcon(
            icon: Icons.warning_rounded,
            color: AppTheme.warningColor,
          ),
          title: tr.pendingPayments,
          content: [
            Text(
              tr.reviewPendingSettlements,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            AppDialogNotice(
              color: AppTheme.warningColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDialogAmountRow(
                    tr.totalPending,
                    _money(totalPending),
                    color: AppTheme.warningColor,
                    isStrong: true,
                  ),
                  const SizedBox(height: 8),
                  Divider(
                    color: AppTheme.warningColor.withValues(alpha: 0.18),
                    height: 1,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr.settlementsToClose,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...pendingSettlements.map(
                    (settlement) =>
                        _buildPendingSettlementPreview(settlement, tr),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr.pendingSettlementsWillBeMarkedComplete(pendingCount),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              tr.settlingWillCloseThesePayments,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          actions: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(tr.cancel),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _performSettle();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.warningColor,
                  foregroundColor: Colors.white,
                ),
                child: Text(tr.settleAnyway),
              ),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AppDialogShell(
        icon: const AppDialogIcon(
          icon: Icons.check_circle_rounded,
          color: AppTheme.successColor,
        ),
        title: tr.settleSplit,
        content: [
          Text(
            tr.allSettlementsAlreadyComplete,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        actions: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr.cancel),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _performSettle();
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.successColor,
                foregroundColor: Colors.white,
              ),
              child: Text(tr.markAsSettled),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _performSettle() async {
    final tr = AppLocalizations.of(context)!;
    await context.read<SplitCubit>().settleSplit(_split!.id!);
    if (mounted) {
      showSuccessSnackbar(context, tr.splitMarkedAsSettled);
      await _loadSplit();
    }
  }

  Future<void> _openEdit() async {
    final repository = context.read<SplitRepository>();
    final latest = await repository.getSplitById(widget.splitId);
    if (!mounted || latest == null) return;
    if (await repository.canEditFinancials(widget.splitId)) {
      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => AddSplitScreen(split: latest)),
      );
      if (saved == true && mounted) await _loadSplit();
      return;
    }
    if (!mounted) return;
    final tr = AppLocalizations.of(context)!;
    final title = TextEditingController(text: latest.title);
    final description = TextEditingController(text: latest.description ?? '');
    final formKey = GlobalKey<FormState>();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr.editSplitExpense),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  decoration: InputDecoration(labelText: tr.titleRequired),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? tr.pleaseEnterTitle
                      : null,
                ),
                TextFormField(
                  controller: description,
                  decoration: InputDecoration(
                    labelText: tr.descriptionOptional,
                  ),
                  maxLines: 3,
                  maxLength: 200,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(tr.cancel),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                try {
                  await repository.updateSplitMetadata(
                    widget.splitId,
                    title.text,
                    description.text,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (error) {
                  if (dialogContext.mounted) {
                    showFailureSnackbar(dialogContext, error.toString());
                  }
                }
              },
              child: Text(tr.save),
            ),
          ],
        ),
      );
      if (saved == true && mounted) {
        await _loadSplit();
        if (mounted) await context.read<SplitCubit>().loadSplits();
      }
    } finally {
      title.dispose();
      description.dispose();
    }
  }

  Future<void> _shareSplitInvoice() async {
    final tr = AppLocalizations.of(context)!;
    var loadingShown = false;

    try {
      final ownerName = await ensureShareOwnerName(context);
      if (ownerName == null || !mounted) return;
      final split = await context.read<SplitRepository>().getSplitById(
        widget.splitId,
      );
      if (split == null || !mounted) return;
      if (split.settlementMode == SplitExpenseModel.reviewRequiredSettlement) {
        showFailureSnackbar(
          context,
          'This expense needs settlement review before an invoice can be shared.',
        );
        return;
      }

      loadingShown = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AppLoadingDialog(message: tr.preparingInvoice),
      );

      final file = await _createSplitInvoiceImage(split, ownerName);

      if (mounted && loadingShown) {
        Navigator.pop(context);
        loadingShown = false;
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: ShareMessageBuilder.splitInvoice(
            tr: tr,
            splitTitle: split.title,
            ownerName: ownerName,
          ),
          subject: tr.splitInvoiceSubject(split.title),
        ),
      );
    } catch (e) {
      if (mounted && loadingShown) {
        Navigator.pop(context);
      }
      if (mounted) {
        showFailureSnackbar(context, '${tr.shareFailed} $e');
      }
    }
  }

  Future<File> _createSplitInvoiceImage(
    SplitExpenseModel split,
    String ownerName,
  ) async {
    final tr = AppLocalizations.of(context)!;
    final participants = split.participants ?? [];
    final userShare = SplitSettlementCalculator.userShare(split, participants);
    final edgeLedger =
        split.settlementMode == SplitExpenseModel.edgeLedgerSettlement;
    final obligations = split.obligations ?? <SplitObligationModel>[];
    final balance = edgeLedger
        ? SplitObligationCalculator.userBalance(obligations) / 100
        : SplitSettlementCalculator.userBalance(split, participants);
    final isSettled = split.status == AppConstants.statusSettled;
    final bills = _billsForDisplay(split, participants);
    final receiptBreakdown = SplitReceiptBreakdown.fromReceipt(
      split,
      split.bills ?? const <SplitBillModel>[],
      participants,
    );
    final width = 1080.0;
    final namesByParticipantId = {
      for (final person in participants)
        person.id: person.contactName ?? tr.unknown,
    };
    String paymentPartyName(int? id) =>
        id == null ? ownerName : namesByParticipantId[id] ?? tr.unknown;
    final legacyRouteEntries = edgeLedger
        ? <SplitSettlementRouteEntry>[]
        : SplitSettlementCalculator.calculateRouteEntries(
            split,
            isSettled
                ? participants
                      .map(
                        (person) => person.copyWith(
                          paid: 0,
                          status: AppConstants.statusPending,
                        ),
                      )
                      .toList()
                : participants,
            userName: ownerName,
            unknownName: tr.unknown,
          );
    final paymentLines = <_InvoicePaymentLine>[];
    if (edgeLedger) {
      for (final obligation in obligations) {
        final amountPaise = isSettled
            ? obligation.amountPaise
            : obligation.remainingPaise;
        if (amountPaise <= 0) continue;
        paymentLines.add((
          direction:
              '${paymentPartyName(obligation.fromParticipantId)} ${tr.toText} ${paymentPartyName(obligation.toParticipantId)}',
          amount:
              '${isSettled ? tr.settled : tr.remaining} ${_money(amountPaise / 100)}',
          progress: !isSettled && obligation.paidPaise > 0
              ? '${tr.settled} ${_money(obligation.paidPaise / 100)}'
              : null,
        ));
      }
    } else {
      for (final step in legacyRouteEntries) {
        if (step.amount <= SplitSettlementCalculator.tolerance) continue;
        paymentLines.add((
          direction: '${step.from.name} ${tr.toText} ${step.to.name}',
          amount:
              '${isSettled ? tr.settled : tr.remaining} ${_money(step.amount)}',
          progress: null,
        ));
      }
    }
    final oneDirectPayment =
        !isSettled &&
        participants.length == 1 &&
        split.settlementRouteMode != AppConstants.splitRouteMediator &&
        paymentLines.length == 1 &&
        (edgeLedger
            ? obligations.where((route) => route.remainingPaise > 0).length ==
                      1 &&
                  obligations.any(
                    (route) =>
                        route.remainingPaise > 0 &&
                        ((route.fromParticipantId == null &&
                                route.toParticipantId ==
                                    participants.single.id) ||
                            (route.toParticipantId == null &&
                                route.fromParticipantId ==
                                    participants.single.id)),
                  )
            : legacyRouteEntries.length == 1 &&
                  ((legacyRouteEntries.single.from.isUser &&
                          legacyRouteEntries.single.to.participant?.contactId ==
                              participants.single.contactId) ||
                      (legacyRouteEntries.single.to.isUser &&
                          legacyRouteEntries
                                  .single
                                  .from
                                  .participant
                                  ?.contactId ==
                              participants.single.contactId)));
    final titleHeight = math.max(
      42.0,
      _invoiceTextHeight(
        split.title,
        width: 480,
        fontSize: 34,
        fontWeight: FontWeight.w800,
      ),
    );
    final invoiceHeadingHeight = math.max(
      70.0,
      _invoiceTextHeight(
            tr.splitInvoice,
            width: 650,
            fontSize: 46,
            fontWeight: FontWeight.w800,
          ) +
          15,
    );
    final generatedDate = DateFormat(
      AppConstants.dateTimeFormat,
      Localizations.localeOf(context).languageCode,
    ).format(DateTime.now());
    final footerHeight = math.max(
      72.0,
      math.max(
            _invoiceTextHeight(
              '${tr.generatedBy} $ownerName',
              width: 430,
              fontSize: 18,
            ),
            _invoiceTextHeight(generatedDate, width: 280, fontSize: 18),
          ) +
          40,
    );
    final billLayouts = [
      for (final bill in bills)
        _measureInvoiceBill(bill, split.date, participants, ownerName, tr),
    ];
    final billTableHeight = bills.isEmpty
        ? 0.0
        : 42.0 +
              billLayouts.fold<double>(
                0,
                (height, layout) =>
                    height +
                    layout.mainHeight +
                    layout.continuationHeights.fold<double>(
                      0,
                      (sum, row) => sum + row,
                    ),
              );
    final subtotal = bills.fold<double>(0, (sum, bill) => sum + bill.amount);
    final gst = _gstBill(split)?.amount ?? 0;
    final discountRate = split.discountMode == SplitExpenseModel.discountPercent
        ? ' (${(split.discountInput / 100).toStringAsFixed(split.discountInput % 100 == 0 ? 0 : 2)}%)'
        : '';
    final adjustmentParts = <String>[
      '${tr.receiptItems} ${_money(subtotal)}',
      if (split.discountAmountPaise > 0)
        '− ${tr.discountAmount}$discountRate ${_money(split.discountAmountPaise / 100)}',
      if (gst > 0) '+ ${tr.gstAmount} ${_money(gst)}',
    ];
    final reconciles =
        SplitBillAllocation.toPaise(subtotal) -
            split.discountAmountPaise +
            SplitBillAllocation.toPaise(gst) ==
        SplitBillAllocation.toPaise(split.totalAmount);
    final adjustmentText = _hasReceiptAdjustments(split)
        ? reconciles
              ? '${adjustmentParts.join(' ')} = ${tr.totalAmount} ${_money(split.totalAmount)}'
              : [
                  '${tr.receiptItems} ${_money(subtotal)}',
                  if (split.discountAmountPaise > 0)
                    '${tr.discountAmount}$discountRate −${_money(split.discountAmountPaise / 100)}',
                  if (gst > 0) '${tr.gstAmount} ${_money(gst)}',
                  '${tr.totalAmount} ${_money(split.totalAmount)}',
                ].join('  •  ')
        : '';
    final adjustmentHeight = adjustmentText.isEmpty
        ? 0.0
        : math.max(
            46.0,
            _invoiceTextHeight(
                  adjustmentText,
                  width: 860,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ) +
                22,
          );
    final breakdownByContact = {
      for (final row in receiptBreakdown ?? <SplitPersonReceiptBreakdown>[])
        row.contactId: row,
    };
    String? calculationFor(int? contactId) {
      final row = breakdownByContact[contactId];
      if (row == null) return null;
      return [
        '${tr.receiptItems} ${_money(row.itemsPaise / 100)}',
        if (row.discountPaise > 0)
          '− ${tr.discountAmount} ${_money(row.discountPaise / 100)}',
        if (row.gstPaise > 0) '+ ${tr.gstAmount} ${_money(row.gstPaise / 100)}',
      ].join(' ');
    }

    final personLines = <_InvoicePersonLine>[
      (
        name: ownerName,
        share: _money(userShare),
        details: [
          if (calculationFor(null) case final calculation?) calculation,
        ],
        inlinePayment: null,
      ),
      for (final person in participants)
        (
          name: person.contactName ?? tr.unknown,
          share: _money(person.shareAmount),
          details: [
            if (calculationFor(person.contactId) case final calculation?)
              calculation,
            if (person.expensePaid > 0 || (!edgeLedger && person.paid > 0))
              [
                if (person.expensePaid > 0)
                  '${tr.paidDuringBill} ${_money(person.expensePaid)}',
                if (!edgeLedger && person.paid > 0)
                  '${tr.settled} ${_money(person.paid)}',
              ].join('  •  '),
          ],
          inlinePayment: oneDirectPayment
              ? '${paymentLines.single.direction}  ${paymentLines.single.amount}${paymentLines.single.progress == null ? '' : '  •  ${paymentLines.single.progress}'}'
              : null,
        ),
    ];
    double personLineHeight(_InvoicePersonLine line) => math.max(
      52.0,
      24 +
          math.max(
            _invoiceTextHeight(
              line.name,
              width: 600,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
            _invoiceTextHeight(
              line.share,
              width: 220,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ) +
          line.details.fold<double>(
            0,
            (height, detail) =>
                height +
                5 +
                _invoiceTextHeight(detail, width: 850, fontSize: 15),
          ) +
          (line.inlinePayment == null
              ? 0
              : 7 +
                    _invoiceTextHeight(
                      line.inlinePayment!,
                      width: 850,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    )),
    );
    final personRowHeights = [
      for (final line in personLines) personLineHeight(line),
    ];
    final peopleHeight = personRowHeights.fold<double>(
      0,
      (sum, row) => sum + row,
    );
    final separatePayments = oneDirectPayment
        ? <_InvoicePaymentLine>[]
        : paymentLines;
    double paymentLineHeight(_InvoicePaymentLine line) => math.max(
      46.0,
      20 +
          math.max(
            _invoiceTextHeight(
              line.direction,
              width: 620,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
            _invoiceTextHeight(
              line.amount,
              width: 200,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ) +
          (line.progress == null
              ? 0
              : 4 +
                    _invoiceTextHeight(
                      line.progress!,
                      width: 620,
                      fontSize: 15,
                    )),
    );
    final paymentRowHeights = [
      for (final line in separatePayments) paymentLineHeight(line),
    ];
    final paymentsHeight = paymentRowHeights.fold<double>(
      0,
      (sum, row) => sum + row,
    );
    final descriptionHeight =
        split.description != null && split.description!.trim().isNotEmpty
        ? math.max(
            54.0,
            _invoiceTextHeight(
                  split.description!.trim(),
                  width: 520,
                  fontSize: 19,
                ) +
                15.0,
          )
        : 0.0;
    const sectionGap = 24.0;
    const titleTableGap = 10.0;
    final summarySupportingHeight = math.max(
      _invoiceTextHeight(
        '${tr.ownerPaid(ownerName)} ${_money(split.paidByUser)}',
        width: 400,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      _invoiceTextHeight(
        '${tr.ownerShare(ownerName)} ${_money(userShare)}',
        width: 400,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
    final summaryHeight = math.max(184.0, 148 + summarySupportingHeight + 18);
    double sectionTitleHeight(String title) => math.max(
      34.0,
      _invoiceTextHeight(
        title,
        width: 600,
        fontSize: 28,
        fontWeight: FontWeight.w800,
      ),
    );
    final billsTitleHeight = sectionTitleHeight(tr.splitBills);
    final peopleTitleHeight = sectionTitleHeight(tr.exportPeopleAndShares);
    final paymentsTitleHeight = sectionTitleHeight(tr.settlementRoute);
    final paymentSubtitle = isSettled
        ? tr.settlementRouteCompleted
        : split.settlementRouteMode == AppConstants.splitRouteMediator
        ? tr.routedThroughTrustedPerson
        : '';
    final paymentSubtitleHeight = paymentSubtitle.isEmpty
        ? 0.0
        : _invoiceTextHeight(paymentSubtitle, width: 860, fontSize: 16);
    final paymentsHeaderHeight =
        paymentsTitleHeight +
        (paymentSubtitle.isEmpty
            ? titleTableGap
            : 4 + paymentSubtitleHeight + 10);
    final billBottomGap = adjustmentText.isNotEmpty ? 10.0 : sectionGap;
    final contentBottom =
        42.0 +
        34.0 +
        44.0 +
        invoiceHeadingHeight +
        28.0 +
        titleHeight +
        descriptionHeight +
        20.0 +
        summaryHeight +
        sectionGap +
        (bills.isEmpty
            ? 0.0
            : billsTitleHeight +
                  titleTableGap +
                  billTableHeight +
                  billBottomGap) +
        (adjustmentText.isEmpty ? 0.0 : adjustmentHeight + sectionGap) +
        peopleTitleHeight +
        titleTableGap +
        peopleHeight +
        (separatePayments.isEmpty
            ? 0.0
            : sectionGap + paymentsHeaderHeight + paymentsHeight);
    const footerGap = 48.0;
    final footerTop = contentBottom + footerGap;
    final height = footerTop + footerHeight + 42;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(width, height);
    const background = Color(0xFFF7F8F5);
    const paperColor = Color(0xFFFFFFFF);
    const textColor = Color(0xFF202124);
    const mutedColor = Color(0xFF68716A);
    const lineColor = Color(0xFFE3E7DF);
    const headerFill = Color(0xFFF0F6EA);
    const primaryColor = Color(0xFF78B83F);
    final receiveColor = AppTheme.moneyInColor;
    final giveColor = AppTheme.moneyOutColor;
    final balanceColor = balance >= 0 ? receiveColor : giveColor;

    canvas.drawRect(Offset.zero & size, Paint()..color = background);

    const pagePadding = 58.0;
    final paperRect = Rect.fromLTWH(
      pagePadding,
      42,
      width - pagePadding * 2,
      height - 84,
    );
    _drawRoundedRect(
      canvas,
      paperRect,
      paperColor,
      radius: 28,
      strokeColor: lineColor,
    );

    var y = paperRect.top + 34;
    final safePageBreaks = <double>[];
    final left = paperRect.left + 34;
    final right = paperRect.right - 34;

    _drawText(
      canvas,
      'HisaabMate',
      Offset(left, y),
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: primaryColor,
    );
    _drawText(
      canvas,
      isSettled ? tr.settledBadge : tr.pendingBadge,
      Offset(right - 150, y + 4),
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: isSettled ? receiveColor : AppTheme.warningColor,
      maxWidth: 150,
      textAlign: TextAlign.right,
    );
    y += 44;
    _drawWrappedInvoiceText(
      canvas,
      tr.splitInvoice,
      Offset(left, y),
      width: 650,
      fontSize: 46,
      fontWeight: FontWeight.w800,
      color: textColor,
    );
    _drawText(
      canvas,
      '#${split.id ?? DateTime.now().millisecondsSinceEpoch}',
      Offset(right - 220, y + 11),
      fontSize: 20,
      fontWeight: FontWeight.w700,
      color: mutedColor,
      maxWidth: 220,
      textAlign: TextAlign.right,
    );
    y += invoiceHeadingHeight;
    _drawHorizontalLine(canvas, left, right, y, lineColor);

    y += 28;
    _drawWrappedInvoiceText(
      canvas,
      split.title,
      Offset(left, y),
      width: 480,
      fontSize: 34,
      fontWeight: FontWeight.w800,
      color: textColor,
    );
    _drawInvoiceMeta(
      canvas,
      label: tr.date,
      value: _invoiceDate(split.date),
      x: right - 320,
      y: y,
      width: 320,
      textColor: textColor,
      mutedColor: mutedColor,
    );
    y += titleHeight;
    if (descriptionHeight > 0) {
      _drawWrappedInvoiceText(
        canvas,
        split.description!.trim(),
        Offset(left, y),
        width: 520,
        fontSize: 19,
        fontWeight: FontWeight.w500,
        color: mutedColor,
      );
      y += descriptionHeight;
    }

    y += 20;
    final summaryTop = y;
    _drawRoundedRect(
      canvas,
      Rect.fromLTWH(left, summaryTop, right - left, summaryHeight),
      headerFill,
      radius: 18,
      strokeColor: lineColor,
    );
    final summaryWidth = (right - left) / 2;
    _drawInvoiceMetric(
      canvas,
      label: tr.totalBill,
      value: _money(split.totalAmount),
      x: left + 22,
      y: summaryTop + 18,
      width: summaryWidth - 28,
      color: textColor,
      mutedColor: mutedColor,
    );
    _drawInvoiceMetric(
      canvas,
      label: balance.abs() < 0.01
          ? tr.ownerBalance(ownerName)
          : balance >= 0
          ? tr.ownerToReceive(ownerName)
          : tr.ownerToPay(ownerName),
      value: _money(balance.abs()),
      x: left + summaryWidth + 12,
      y: summaryTop + 18,
      width: summaryWidth - 28,
      color: balance.abs() < 0.01 ? textColor : balanceColor,
      mutedColor: mutedColor,
    );
    _drawHorizontalLine(
      canvas,
      left + 22,
      right - 22,
      summaryTop + 124,
      lineColor,
    );
    _drawWrappedInvoiceText(
      canvas,
      '${tr.ownerPaid(ownerName)} ${_money(split.paidByUser)}',
      Offset(left + 22, summaryTop + 142),
      width: summaryWidth - 44,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: mutedColor,
    );
    _drawWrappedInvoiceText(
      canvas,
      '${tr.ownerShare(ownerName)} ${_money(userShare)}',
      Offset(left + summaryWidth + 12, summaryTop + 142),
      width: summaryWidth - 34,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: mutedColor,
    );
    y += summaryHeight + sectionGap;
    safePageBreaks.add(y);

    if (bills.isNotEmpty) {
      _drawInvoiceSectionTitle(canvas, tr.splitBills, left, y, textColor);
      _drawText(
        canvas,
        '${bills.length} ${bills.length == 1 ? tr.expense : tr.expenses}',
        Offset(right - 180, y + 5),
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: mutedColor,
        maxWidth: 180,
        textAlign: TextAlign.right,
      );
      y += billsTitleHeight + titleTableGap;
      var billBreak = y + 42;
      for (var index = 0; index < bills.length; index++) {
        final layout = billLayouts[index];
        billBreak += layout.mainHeight;
        safePageBreaks.add(billBreak);
        for (final continuationHeight in layout.continuationHeights) {
          billBreak += continuationHeight;
          safePageBreaks.add(billBreak);
        }
      }
      _drawBillsInvoiceTable(
        canvas,
        Rect.fromLTWH(left, y, right - left, billTableHeight),
        bills,
        billLayouts,
        split.date,
        participants,
        ownerName,
        textColor,
        mutedColor,
        lineColor,
        headerFill,
        tr,
      );
      y += billTableHeight + billBottomGap;
      safePageBreaks.add(y);
    }

    if (adjustmentText.isNotEmpty) {
      _drawRoundedRect(
        canvas,
        Rect.fromLTWH(left, y, right - left, adjustmentHeight),
        headerFill,
        radius: 12,
      );
      _drawWrappedInvoiceText(
        canvas,
        adjustmentText,
        Offset(left + 18, y + 11),
        width: 860,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: textColor,
      );
      y += adjustmentHeight + sectionGap;
      safePageBreaks.add(y);
    }

    _drawInvoiceSectionTitle(
      canvas,
      tr.exportPeopleAndShares,
      left,
      y,
      textColor,
    );
    y += peopleTitleHeight + titleTableGap;
    for (var index = 0; index < personLines.length; index++) {
      final line = personLines[index];
      final rowHeight = personRowHeights[index];
      if (index > 0) _drawHorizontalLine(canvas, left, right, y, lineColor);
      final nameHeight = _invoiceTextHeight(
        line.name,
        width: 600,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      );
      final shareHeight = _invoiceTextHeight(
        line.share,
        width: 220,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      );
      _drawWrappedInvoiceText(
        canvas,
        line.name,
        Offset(left + 16, y + 12),
        width: 600,
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: textColor,
      );
      _drawWrappedInvoiceText(
        canvas,
        line.share,
        Offset(right - 236, y + 12),
        width: 220,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: textColor,
        align: TextAlign.right,
      );
      var detailY = y + 12 + math.max(nameHeight, shareHeight);
      for (final detail in line.details) {
        detailY += 5;
        _drawWrappedInvoiceText(
          canvas,
          detail,
          Offset(left + 16, detailY),
          width: 850,
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: mutedColor,
        );
        detailY += _invoiceTextHeight(detail, width: 850, fontSize: 15);
      }
      if (line.inlinePayment != null) {
        detailY += 7;
        _drawWrappedInvoiceText(
          canvas,
          line.inlinePayment!,
          Offset(left + 16, detailY),
          width: 850,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppTheme.splitColor,
        );
      }
      y += rowHeight;
      safePageBreaks.add(y);
    }

    if (separatePayments.isNotEmpty) {
      y += sectionGap;
      _drawInvoiceSectionTitle(canvas, tr.settlementRoute, left, y, textColor);
      if (paymentSubtitle.isNotEmpty) {
        _drawWrappedInvoiceText(
          canvas,
          paymentSubtitle,
          Offset(left, y + paymentsTitleHeight + 4),
          width: 860,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: mutedColor,
        );
      }
      y += paymentsHeaderHeight;
      for (var index = 0; index < separatePayments.length; index++) {
        final line = separatePayments[index];
        final rowHeight = paymentRowHeights[index];
        if (index > 0) _drawHorizontalLine(canvas, left, right, y, lineColor);
        _drawWrappedInvoiceText(
          canvas,
          line.direction,
          Offset(left + 16, y + 10),
          width: 620,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textColor,
        );
        _drawWrappedInvoiceText(
          canvas,
          line.amount,
          Offset(right - 216, y + 10),
          width: 200,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppTheme.splitColor,
          align: TextAlign.right,
        );
        if (line.progress != null) {
          final directionHeight = _invoiceTextHeight(
            line.direction,
            width: 620,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          );
          final amountHeight = _invoiceTextHeight(
            line.amount,
            width: 200,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          );
          _drawWrappedInvoiceText(
            canvas,
            line.progress!,
            Offset(left + 16, y + 14 + math.max(directionHeight, amountHeight)),
            width: 620,
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: mutedColor,
          );
        }
        y += rowHeight;
        safePageBreaks.add(y);
      }
    }

    assert((y - contentBottom).abs() < 0.01);
    y = footerTop;
    _drawHorizontalLine(canvas, left, right, y, lineColor);
    _drawWrappedInvoiceText(
      canvas,
      '${tr.generatedBy} $ownerName',
      Offset(left, y + 24),
      width: 430,
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: mutedColor,
    );
    _drawWrappedInvoiceText(
      canvas,
      generatedDate,
      Offset(right - 280, y + 24),
      width: 280,
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: mutedColor,
      align: TextAlign.right,
    );

    final picture = recorder.endRecording();
    final dir = await getTemporaryDirectory();
    final stem =
        'split_invoice_${split.id ?? DateTime.now().millisecondsSinceEpoch}_${_safeFilePart(split.title)}';
    try {
      if (height <= 4096) {
        final image = await picture.toImage(width.toInt(), height.ceil());
        try {
          final byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData == null) throw StateError('Could not render invoice.');
          final file = File('${dir.path}/$stem.png');
          await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
          return file;
        } finally {
          image.dispose();
        }
      }

      final pdf = pw.Document();
      final pageWidth = PdfPageFormat.a4.width;
      final pageHeightPixels = (width * PdfPageFormat.a4.height / pageWidth)
          .floor();
      for (var top = 0; top < height.ceil();) {
        final target = math.min(height.ceil(), top + pageHeightPixels);
        final candidates = safePageBreaks
            .where((position) => position > top + 1 && position <= target)
            .toList();
        final bottom = target == height.ceil() || candidates.isEmpty
            ? target
            : candidates.last.ceil();
        final chunkHeight = bottom - top;
        final pageRecorder = ui.PictureRecorder();
        final pageCanvas = Canvas(pageRecorder);
        pageCanvas.translate(0, -top.toDouble());
        pageCanvas.drawPicture(picture);
        final pagePicture = pageRecorder.endRecording();
        final pageImage = await pagePicture.toImage(width.toInt(), chunkHeight);
        pagePicture.dispose();
        try {
          final byteData = await pageImage.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData == null) throw StateError('Could not render invoice.');
          final memoryImage = pw.MemoryImage(byteData.buffer.asUint8List());
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              margin: pw.EdgeInsets.zero,
              build: (_) => pw.Align(
                alignment: pw.Alignment.topCenter,
                child: pw.Image(
                  memoryImage,
                  width: pageWidth,
                  height: chunkHeight * pageWidth / width,
                  fit: pw.BoxFit.fill,
                ),
              ),
            ),
          );
        } finally {
          pageImage.dispose();
        }
        top = bottom;
      }
      final file = File('${dir.path}/$stem.pdf');
      await file.writeAsBytes(await pdf.save(), flush: true);
      return file;
    } finally {
      picture.dispose();
    }
  }

  String _money(double amount) => CurrencyFormatter.format(amount);

  String _invoiceDate(DateTime date) => DateFormat(
    AppConstants.dateFormat,
    Localizations.localeOf(context).languageCode,
  ).format(date);

  bool _hasDistinctBillDate(DateTime billDate, DateTime splitDate) =>
      billDate.year != splitDate.year ||
      billDate.month != splitDate.month ||
      billDate.day != splitDate.day;

  String _safeFilePart(String value) {
    final safe = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return safe.isEmpty
        ? 'split'
        : safe.substring(0, math.min(40, safe.length));
  }

  void _drawHorizontalLine(
    Canvas canvas,
    double left,
    double right,
    double y,
    Color color,
  ) {
    canvas.drawLine(
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..color = color
        ..strokeWidth = 1.5,
    );
  }

  void _drawVerticalLine(
    Canvas canvas,
    double x,
    double top,
    double bottom,
    Color color,
  ) {
    canvas.drawLine(
      Offset(x, top),
      Offset(x, bottom),
      Paint()
        ..color = color
        ..strokeWidth = 1.2,
    );
  }

  void _drawInvoiceMeta(
    Canvas canvas, {
    required String label,
    required String value,
    required double x,
    required double y,
    required double width,
    required Color textColor,
    required Color mutedColor,
  }) {
    _drawText(
      canvas,
      label,
      Offset(x, y),
      fontSize: 17,
      fontWeight: FontWeight.w700,
      color: mutedColor,
      maxWidth: width,
      textAlign: TextAlign.right,
    );
    _drawText(
      canvas,
      value,
      Offset(x, y + 24),
      fontSize: 19,
      fontWeight: FontWeight.w800,
      color: textColor,
      maxWidth: width,
      textAlign: TextAlign.right,
    );
  }

  void _drawInvoiceMetric(
    Canvas canvas, {
    required String label,
    required String value,
    required double x,
    required double y,
    required double width,
    required Color color,
    required Color mutedColor,
  }) {
    _drawWrappedInvoiceText(
      canvas,
      label,
      Offset(x, y),
      width: width,
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: mutedColor,
    );
    _drawText(
      canvas,
      value,
      Offset(x, y + 52),
      fontSize: 31,
      fontWeight: FontWeight.w800,
      color: color,
      maxWidth: width,
    );
  }

  void _drawInvoiceSectionTitle(
    Canvas canvas,
    String title,
    double x,
    double y,
    Color color,
  ) {
    _drawWrappedInvoiceText(
      canvas,
      title,
      Offset(x, y),
      width: 600,
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: color,
    );
  }

  void _drawBillsInvoiceTable(
    Canvas canvas,
    Rect rect,
    List<SplitBillModel> bills,
    List<_InvoiceBillLayout> layouts,
    DateTime splitDate,
    List<SplitParticipantModel> participants,
    String ownerName,
    Color textColor,
    Color mutedColor,
    Color lineColor,
    Color headerFill,
    AppLocalizations tr,
  ) {
    final tableRRect = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    final headerRect = Rect.fromLTWH(rect.left, rect.top, rect.width, 42);
    canvas.drawRRect(tableRRect, Paint()..color = Colors.white);
    canvas.save();
    canvas.clipRRect(tableRRect);
    canvas.drawRect(headerRect, Paint()..color = headerFill);
    canvas.restore();
    _drawBillTableVerticals(canvas, rect, lineColor);
    _drawHorizontalLine(
      canvas,
      rect.left,
      rect.right,
      headerRect.bottom,
      lineColor,
    );
    _drawBillTableText(
      canvas,
      headerRect,
      tr.billName,
      0.02,
      0.40,
      mutedColor,
      isHeader: true,
    );
    _drawBillTableText(
      canvas,
      headerRect,
      tr.splitAmong,
      0.46,
      0.33,
      mutedColor,
      isHeader: true,
    );
    _drawBillTableText(
      canvas,
      headerRect,
      tr.amount,
      0.84,
      0.14,
      mutedColor,
      isHeader: true,
      alignRight: true,
    );

    var y = rect.top + 42;
    for (var billIndex = 0; billIndex < bills.length; billIndex++) {
      final bill = bills[billIndex];
      final layout = layouts[billIndex];
      final billRowHeight = layout.mainHeight;
      final leftX = rect.left + 18;
      var leftY = y + 10;
      _drawWrappedInvoiceText(
        canvas,
        bill.title,
        Offset(leftX, leftY),
        width: 358,
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: textColor,
      );
      leftY +=
          _invoiceTextHeight(
            bill.title,
            width: 358,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ) +
          4;
      final payerLine =
          '${tr.paidBy}: ${_billPayerName(bill, ownerName, tr.unknown)}';
      _drawWrappedInvoiceText(
        canvas,
        payerLine,
        Offset(leftX, leftY),
        width: 358,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: mutedColor,
      );
      leftY += _invoiceTextHeight(payerLine, width: 358, fontSize: 14);
      if (_hasDistinctBillDate(bill.date, splitDate)) {
        leftY += 4;
        final dateLine = _invoiceDate(bill.date);
        _drawWrappedInvoiceText(
          canvas,
          dateLine,
          Offset(leftX, leftY),
          width: 358,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: mutedColor,
        );
        leftY += _invoiceTextHeight(dateLine, width: 358, fontSize: 14);
      }
      final note = bill.note?.trim();
      if (note != null && note.isNotEmpty) {
        leftY += 5;
        _drawWrappedInvoiceText(
          canvas,
          '${tr.note}: $note',
          Offset(leftX, leftY),
          width: 358,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: mutedColor,
        );
      }
      if (bill.shares.isEmpty) {
        _drawWrappedInvoiceText(
          canvas,
          tr.shareDetailsNotRecorded,
          Offset(rect.left + rect.width * 0.44 + 16, y + 8),
          width: 308,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: mutedColor,
        );
      } else {
        var shareY = y + 8;
        for (
          var shareIndex = 0;
          shareIndex < layout.mainShareCount;
          shareIndex++
        ) {
          final share = bill.shares[shareIndex];
          final shareHeight = _invoiceBillContinuationHeight(
            share,
            participants,
            ownerName,
            tr,
          );
          _drawWrappedInvoiceText(
            canvas,
            _invoiceBillShareLine(share, participants, ownerName, tr),
            Offset(rect.left + rect.width * 0.44 + 16, shareY + 5),
            width: 308,
            fontSize: 14,
            fontWeight: shareIndex == 0 ? FontWeight.w700 : FontWeight.w600,
            color: textColor,
          );
          shareY += shareHeight;
          if (shareIndex < layout.mainShareCount - 1) {
            _drawHorizontalLine(
              canvas,
              rect.left + rect.width * 0.44,
              rect.left + rect.width * 0.82,
              shareY,
              lineColor,
            );
          }
        }
      }
      _drawWrappedInvoiceText(
        canvas,
        _money(bill.amount),
        Offset(rect.left + rect.width * 0.82 + 14, y + 10),
        width: 133,
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: textColor,
        align: TextAlign.right,
      );
      y += billRowHeight;
      if (y < rect.bottom - 0.5) {
        final hasMoreShares = layout.continuationHeights.isNotEmpty;
        _drawHorizontalLine(
          canvas,
          hasMoreShares ? rect.left + rect.width * 0.44 : rect.left,
          hasMoreShares ? rect.left + rect.width * 0.82 : rect.right,
          y,
          lineColor,
        );
      }
      for (
        var shareIndex = layout.mainShareCount;
        shareIndex < bill.shares.length;
        shareIndex++
      ) {
        final share = bill.shares[shareIndex];
        _drawWrappedInvoiceText(
          canvas,
          _invoiceBillShareLine(share, participants, ownerName, tr),
          Offset(rect.left + rect.width * 0.44 + 16, y + 6),
          width: 308,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: textColor,
        );
        y += layout.continuationHeights[shareIndex - layout.mainShareCount];
        if (y < rect.bottom - 0.5) {
          final hasMoreShares = shareIndex < bill.shares.length - 1;
          _drawHorizontalLine(
            canvas,
            hasMoreShares ? rect.left + rect.width * 0.44 : rect.left,
            hasMoreShares ? rect.left + rect.width * 0.82 : rect.right,
            y,
            lineColor,
          );
        }
      }
    }
    canvas.drawRRect(
      tableRRect,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _drawBillTableVerticals(Canvas canvas, Rect rect, Color color) {
    for (final factor in [0.44, 0.82]) {
      _drawVerticalLine(
        canvas,
        rect.left + rect.width * factor,
        rect.top,
        rect.bottom,
        color,
      );
    }
  }

  _InvoiceBillLayout _measureInvoiceBill(
    SplitBillModel bill,
    DateTime splitDate,
    List<SplitParticipantModel> participants,
    String ownerName,
    AppLocalizations tr,
  ) {
    final mainHeight = _invoiceBillMainHeight(
      bill,
      splitDate,
      participants,
      ownerName,
      tr,
    );
    final shareHeights = [
      for (final share in bill.shares)
        _invoiceBillContinuationHeight(share, participants, ownerName, tr),
    ];
    var mainShareCount = 0;
    var usedHeight = 0.0;
    for (final shareHeight in shareHeights) {
      if (mainShareCount > 0 && usedHeight + shareHeight > mainHeight - 16) {
        break;
      }
      usedHeight += shareHeight;
      mainShareCount++;
    }
    return (
      mainHeight: mainHeight,
      mainShareCount: mainShareCount,
      continuationHeights: shareHeights.skip(mainShareCount).toList(),
    );
  }

  double _invoiceBillMainHeight(
    SplitBillModel bill,
    DateTime splitDate,
    List<SplitParticipantModel> participants,
    String ownerName,
    AppLocalizations tr,
  ) {
    final payerLine =
        '${tr.paidBy}: ${_billPayerName(bill, ownerName, tr.unknown)}';
    var leftHeight =
        _invoiceTextHeight(
          bill.title,
          width: 358,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ) +
        4 +
        _invoiceTextHeight(payerLine, width: 358, fontSize: 14);
    if (_hasDistinctBillDate(bill.date, splitDate)) {
      leftHeight +=
          4 +
          _invoiceTextHeight(_invoiceDate(bill.date), width: 358, fontSize: 14);
    }
    final note = bill.note?.trim();
    if (note != null && note.isNotEmpty) {
      leftHeight +=
          5 + _invoiceTextHeight('${tr.note}: $note', width: 358, fontSize: 14);
    }
    final firstShare = bill.shares.firstOrNull;
    final shareLine = firstShare == null
        ? tr.shareDetailsNotRecorded
        : _invoiceBillShareLine(firstShare, participants, ownerName, tr);
    final shareHeight = _invoiceTextHeight(
      shareLine,
      width: 308,
      fontSize: 14,
      fontWeight: firstShare == null ? FontWeight.w500 : FontWeight.w700,
    );
    final amountHeight = _invoiceTextHeight(
      _money(bill.amount),
      width: 133,
      fontSize: 16,
      fontWeight: FontWeight.w800,
    );
    return math.max(
      48,
      math.max(leftHeight, math.max(shareHeight, amountHeight)) + 16,
    );
  }

  double _invoiceBillContinuationHeight(
    SplitBillShareModel share,
    List<SplitParticipantModel> participants,
    String ownerName,
    AppLocalizations tr,
  ) {
    return math.max(
      28,
      _invoiceTextHeight(
            _invoiceBillShareLine(share, participants, ownerName, tr),
            width: 308,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ) +
          12,
    );
  }

  String _invoiceBillShareLine(
    SplitBillShareModel share,
    List<SplitParticipantModel> participants,
    String ownerName,
    AppLocalizations tr,
  ) {
    final name = share.contactId == null
        ? ownerName
        : participants
                  .where((person) => person.contactId == share.contactId)
                  .map((person) => person.contactName ?? tr.unknown)
                  .firstOrNull ??
              tr.unknown;
    return '$name: ${_money(SplitBillAllocation.toRupees(share.amountPaise))}';
  }

  void _drawBillTableText(
    Canvas canvas,
    Rect rect,
    String text,
    double leftFactor,
    double widthFactor,
    Color color, {
    bool isHeader = false,
    bool alignRight = false,
  }) {
    const fontSize = 16.0;
    final columnLeft = rect.left + rect.width * leftFactor;
    final columnWidth = rect.width * widthFactor;
    final textHeight = _invoiceTextHeight(
      text,
      width: columnWidth,
      fontSize: fontSize,
      fontWeight: isHeader ? FontWeight.w800 : FontWeight.w700,
    );
    _drawWrappedInvoiceText(
      canvas,
      text,
      Offset(columnLeft, rect.top + (rect.height - textHeight) / 2),
      width: columnWidth,
      fontSize: fontSize,
      fontWeight: isHeader ? FontWeight.w800 : FontWeight.w700,
      color: color,
      align: alignRight ? TextAlign.right : TextAlign.left,
    );
  }

  void _drawRoundedRect(
    Canvas canvas,
    Rect rect,
    Color color, {
    double radius = 18,
    Color? strokeColor,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rrect, Paint()..color = color);
    if (strokeColor != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    double? maxWidth,
    TextAlign textAlign = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'ExportLatin',
          fontFamilyFallback: const ['ExportDevanagari'],
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
          height: 1.15,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
      textAlign: textAlign,
    )..layout(maxWidth: maxWidth ?? double.infinity);
    painter.paint(canvas, offset);
  }

  double _invoiceTextHeight(
    String value, {
    required double width,
    required double fontSize,
    FontWeight fontWeight = FontWeight.w500,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: 'ExportLatin',
          fontFamilyFallback: const ['ExportDevanagari'],
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.2,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout(maxWidth: width);
    return painter.height;
  }

  void _drawWrappedInvoiceText(
    Canvas canvas,
    String value,
    Offset offset, {
    required double width,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: 'ExportLatin',
          fontFamilyFallback: const ['ExportDevanagari'],
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
          height: 1.2,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: align,
    )..layout(maxWidth: width);
    painter.paint(canvas, offset);
  }

  void _showDeleteConfirmation() {
    final tr = AppLocalizations.of(context)!;
    final pageContext = context;
    showDialog(
      context: pageContext,
      builder: (dialogContext) => DeleteSplitExpenseDialog(
        onConfirm: () async {
          await pageContext.read<SplitCubit>().deleteSplit(_split!.id!);
          if (pageContext.mounted) {
            showSuccessSnackbar(pageContext, tr.splitExpenseDeleted);
            Navigator.pop(pageContext, true);
          }
        },
      ),
    );
  }
}

class _SettlementReviewDialog extends StatefulWidget {
  final int splitId;
  final List<SplitParticipantModel> participants;
  final List<SplitObligationModel> routes;
  final List<SplitReviewEffect> effects;
  final Map<int?, String> names;
  final Map<int?, int> contacts;
  final SplitRepository repository;

  const _SettlementReviewDialog({
    required this.splitId,
    required this.participants,
    required this.routes,
    required this.effects,
    required this.names,
    required this.contacts,
    required this.repository,
  });

  @override
  State<_SettlementReviewDialog> createState() =>
      _SettlementReviewDialogState();
}

class _SettlementReviewDialogState extends State<_SettlementReviewDialog> {
  final Map<int, int?> _assignments = {};
  final Map<int, TextEditingController> _manualControllers = {};
  final TextEditingController _noteController = TextEditingController();
  bool _acknowledgeCorrection = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    for (final route in widget.routes) {
      _manualControllers[route.routeOrder] = TextEditingController(
        text: '0.00',
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _manualControllers.values) {
      controller.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  String _routeName(SplitObligationModel route) {
    final from = route.fromParticipantId == null
        ? 'You'
        : (widget.names[route.fromParticipantId] ?? 'Unknown');
    final to = route.toParticipantId == null
        ? 'You'
        : (widget.names[route.toParticipantId] ?? 'Unknown');
    return '$from → $to (${CurrencyFormatter.format(route.amountPaise / 100)})';
  }

  int? _parsePaise(String raw) {
    final value = raw.trim();
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.split('.');
    final paise =
        '${parts.first}${parts.length == 1 ? '00' : parts.last.padRight(2, '0')}';
    return int.tryParse(paise);
  }

  void _setError(String message) {
    if (!_isSaving) setState(() => _errorMessage = message);
  }

  String _messageFor(Object error) {
    return error
        .toString()
        .replaceFirst(RegExp(r'^(Bad state|Invalid argument\(s\)): '), '')
        .replaceFirst('Exception: ', '');
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (_assignments.length != widget.effects.length ||
        _assignments.values.any((value) => value == null)) {
      _setError('Assign every contact settlement.');
      return;
    }

    final manual = <int, int>{};
    for (final route in widget.routes) {
      final value = _parsePaise(_manualControllers[route.routeOrder]!.text);
      if (value == null || value > route.amountPaise) {
        _setError('Check each route payment amount.');
        return;
      }
      manual[route.routeOrder] = value;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await widget.repository.completeSettlementReview(
        widget.splitId,
        effectRouteOrders: _assignments.map(
          (key, value) => MapEntry(key, value!),
        ),
        manualPaidByRouteOrder: manual,
        note: _noteController.text,
        acknowledgeBalanceCorrection: _acknowledgeCorrection,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = _messageFor(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        title: const Text('Review group payments'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Assign each linked contact settlement to the actual transfer.',
                ),
                const SizedBox(height: 8),
                if (_errorMessage != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: colorScheme.onErrorContainer,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(
                                color: colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (widget.effects.isEmpty)
                  const Text('No linked contact settlements were recorded.'),
                ...widget.effects.map((effect) {
                  final candidates = widget.routes.where((route) {
                    if (!route.affectsUser) return false;
                    final contactId =
                        widget.contacts[route.fromParticipantId ??
                            route.toParticipantId];
                    final direction = route.userReceives
                        ? AppConstants.typeLend
                        : AppConstants.typeBorrow;
                    return contactId == effect.contactId &&
                        direction == effect.direction;
                  }).toList();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DropdownButtonFormField<int>(
                      initialValue: _assignments[effect.id],
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText:
                            '${effect.contactName} • ${CurrencyFormatter.format(effect.amountPaise / 100)}',
                      ),
                      items: candidates
                          .map(
                            (route) => DropdownMenuItem<int>(
                              value: route.routeOrder,
                              child: Text(
                                _routeName(route),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (value) => setState(() {
                              _assignments[effect.id] = value;
                              _errorMessage = null;
                            }),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                const Text(
                  'Add actual payments made outside contact settlements. '
                  'Old participant paid markers are unverified.',
                ),
                ...widget.routes.map(
                  (route) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: _manualControllers[route.routeOrder],
                      enabled: !_isSaving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() => _errorMessage = null),
                      decoration: InputDecoration(
                        labelText: _routeName(route),
                        prefixText: '₹ ',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _noteController,
                  enabled: !_isSaving,
                  maxLines: 2,
                  onChanged: (_) => setState(() => _errorMessage = null),
                  decoration: const InputDecoration(
                    labelText: 'How were these payments verified?',
                  ),
                ),
                CheckboxListTile(
                  value: _acknowledgeCorrection,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'I confirm any change to the previously '
                    'unverified contact balances.',
                  ),
                  onChanged: _isSaving
                      ? null
                      : (value) => setState(() {
                          _acknowledgeCorrection = value ?? false;
                          _errorMessage = null;
                        }),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: _isSaving ? null : _submit,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Complete review'),
          ),
        ],
      ),
    );
  }
}

class _ObligationPaymentDialog extends StatefulWidget {
  final SplitObligationModel obligation;
  final String from;
  final String to;
  final SplitRepository repository;

  const _ObligationPaymentDialog({
    required this.obligation,
    required this.from,
    required this.to,
    required this.repository,
  });

  @override
  State<_ObligationPaymentDialog> createState() =>
      _ObligationPaymentDialogState();
}

class _ObligationPaymentDialogState extends State<_ObligationPaymentDialog> {
  final TextEditingController _amountController = TextEditingController();
  bool _isPartialSettle = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int? _parsePaise(String raw) {
    final value = raw.trim();
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.split('.');
    final paise =
        '${parts.first}${parts.length == 1 ? '00' : parts.last.padRight(2, '0')}';
    return int.tryParse(paise);
  }

  String _messageFor(Object error) {
    final message = error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('Invalid argument(s): ', '')
        .replaceFirst('Exception: ', '');
    if (message.contains('payment changed')) {
      return AppLocalizations.of(context)!.settlementBalancesChanged;
    }
    return message;
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final amountPaise = _isPartialSettle
        ? _parsePaise(_amountController.text)
        : widget.obligation.remainingPaise;
    if (amountPaise == null ||
        amountPaise <= 0 ||
        amountPaise > widget.obligation.remainingPaise) {
      setState(
        () => _errorMessage = AppLocalizations.of(
          context,
        )!.partialPaymentAmountInvalid,
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await widget.repository.recordObligationPayment(
        widget.obligation.id!,
        amountPaise,
        expectedRemainingPaise: widget.obligation.remainingPaise,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = _messageFor(error);
      });
    }
  }

  @override
  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final amount = CurrencyFormatter.format(
      widget.obligation.remainingPaise / 100,
    );

    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        actionsPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        title: Row(
          children: [
            Icon(Icons.payments_outlined, color: colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(tr.settleObligation)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Summary block: route + remaining
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.from} → ${widget.to}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '${tr.remaining}:',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          amount,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SettlementModeSelector(
                isPartial: _isPartialSettle,
                activeColor: colorScheme.primary,
                inactiveColor: colorScheme.onSurfaceVariant,
                onChanged: (isPartial) {
                  setState(() {
                    _isPartialSettle = isPartial;
                    _errorMessage = null;
                    if (!isPartial) _amountController.clear();
                  });
                },
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _isPartialSettle
                      ? TextField(
                          controller: _amountController,
                          enabled: !_isSaving,
                          autofocus: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) =>
                              setState(() => _errorMessage = null),
                          decoration: InputDecoration(
                            labelText: tr.amountPaid,
                            prefixText: '₹ ',
                          ),
                        )
                      : Text(
                          tr.confirmFullTransfer(amount),
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 18,
                          color: colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(tr.cancel),
          ),
          FilledButton(
            onPressed: _isSaving ? null : _submit,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    _isPartialSettle
                        ? tr.recordPayment
                        : tr.settleRouteAmount(amount),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DirectedBulkSettlementDialog extends StatefulWidget {
  final int splitId;
  final SplitRepository repository;
  final Map<int, int> expectedRemainingPaiseByObligation;
  final List<String> transferLabels;

  const _DirectedBulkSettlementDialog({
    required this.splitId,
    required this.repository,
    required this.expectedRemainingPaiseByObligation,
    required this.transferLabels,
  });

  @override
  State<_DirectedBulkSettlementDialog> createState() =>
      _DirectedBulkSettlementDialogState();
}

class _DirectedBulkSettlementDialogState
    extends State<_DirectedBulkSettlementDialog> {
  bool _isSaving = false;
  String? _errorMessage;

  String _messageFor(Object error) {
    final message = error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('Exception: ', '');
    if (message.contains('remaining transfers changed')) {
      return AppLocalizations.of(context)!.settlementBalancesChanged;
    }
    return message;
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await widget.repository.settleSplit(
        widget.splitId,
        expectedRemainingPaiseByObligation:
            widget.expectedRemainingPaiseByObligation,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = _messageFor(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        title: Text(tr.settleAllRemainingTransfers),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...widget.transferLabels.map(
                (label) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(label),
                ),
              ),
              const SizedBox(height: 8),
              Text(tr.confirmAllTransfersActuallyPaid),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(tr.cancel),
          ),
          FilledButton(
            onPressed: _isSaving ? null : _submit,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(tr.confirm),
          ),
        ],
      ),
    );
  }
}

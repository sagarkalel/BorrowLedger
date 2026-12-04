import 'package:borrow_ledger/core/constants/app_functions.dart';
import 'package:borrow_ledger/core/utils/currency_formatter.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_allocation.dart';
import 'package:borrow_ledger/core/utils/split_receipt_breakdown.dart';
import 'package:borrow_ledger/core/utils/form_input_utils.dart';
import 'package:borrow_ledger/core/utils/split_settlement_calculator.dart';
import 'package:borrow_ledger/data/models/split_model.dart';
import 'package:borrow_ledger/core/services/receipt_attachment_service.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/contact_model.dart';
import '../../data/repositories/contact_repository.dart';
import '../cubit/split_cubit.dart';
import '../widgets/app_amount_field.dart';
import '../widgets/app_date_field.dart';
import '../widgets/app_dialog_components.dart';
import '../widgets/app_list_avatar.dart';
import '../widgets/app_pill_badge.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/group_payment_coverage_summary.dart';
import '../widgets/person_picker_sheet.dart';
import '../widgets/receipt_adjustment_dialog.dart';
import '../widgets/receipt_attachment_editor.dart';
import '../widgets/split_user_share_summary.dart';
import '../widgets/split_receipt_share_breakdown.dart';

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

class AddSplitScreen extends StatefulWidget {
  final SplitExpenseModel? split;
  final int? prefilledContactId;

  const AddSplitScreen({super.key, this.split, this.prefilledContactId});

  @override
  State<AddSplitScreen> createState() => _AddSplitScreenState();
}

class _AddSplitScreenState extends State<AddSplitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _discountController = TextEditingController();
  final _gstController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  final List<ParticipantData> _participants = [];
  final List<BillData> _bills = [];
  int? _gstBillId;
  String _discountMode = SplitExpenseModel.discountAmount;
  int? _checkoutPayerContactId;
  bool _checkoutPayerChosen = false;
  bool _splitEqually = true;
  bool _saving = false;
  bool get _isPerBill =>
      widget.split == null ||
      widget.split!.allocationMode == SplitExpenseModel.perBillAllocation;
  String _settlementRouteMode = AppConstants.splitRouteOptimized;
  int? _settlementMediatorContactId;
  ReceiptAttachmentModel? _existingReceipt;
  ReceiptAttachmentDraft? _receiptDraft;
  bool _removeExistingReceipt = false;

  @override
  void initState() {
    super.initState();

    // If editing, populate fields
    if (widget.split != null) {
      _titleController.text = widget.split!.title;
      _descriptionController.text = widget.split!.description ?? '';
      _discountMode = widget.split!.discountMode;
      _discountController.text =
          _discountMode == SplitExpenseModel.discountPercent
          ? (widget.split!.discountInput / 100).toStringAsFixed(2)
          : SplitBillAllocation.toRupees(
              widget.split!.discountInput,
            ).toStringAsFixed(2);
      _checkoutPayerContactId = widget.split!.checkoutPayerContactId;
      _checkoutPayerChosen = widget.split!.checkoutPayerChosen;
      _selectedDate = widget.split!.date;
      _settlementRouteMode = widget.split!.settlementRouteMode;
      _settlementMediatorContactId = widget.split!.settlementMediatorContactId;
      if (!_isPerBill) _splitEqually = false;

      // Load participants
      if (widget.split!.participants != null) {
        for (var p in widget.split!.participants!) {
          _participants.add(
            ParticipantData(
              contact: ContactModel(
                id: p.contactId,
                name: p.contactName ?? '-',
                avatar: p.contactAvatar,
              ),
              shareAmount: p.shareAmount,
              expensePaid: p.expensePaid,
              paidAmount: p.paid,
            ),
          );
        }
      }

      _initializeBillsFromSplit(widget.split!);
      _loadExistingReceipt(widget.split!.id);

      if (_settlementRouteMode == AppConstants.splitRouteMediator &&
          _settlementMediatorContactId != null &&
          !_participants.any(
            (participant) =>
                participant.contact.id == _settlementMediatorContactId,
          )) {
        _settlementRouteMode = AppConstants.splitRouteOptimized;
        _settlementMediatorContactId = null;
      }
    }

    if (widget.split == null && widget.prefilledContactId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _addPrefilledContact();
      });
    }
  }

  Future<void> _loadExistingReceipt(int? id) async {
    if (id == null) return;
    final attachment = await ReceiptAttachmentService.instance.getForSplit(id);
    if (mounted) setState(() => _existingReceipt = attachment);
  }

  Future<void> _addPrefilledContact() async {
    final contactId = widget.prefilledContactId;
    if (!mounted || widget.split != null || contactId == null) return;

    final contactSummary = await context
        .read<ContactRepository>()
        .getContactById(contactId);
    if (!mounted || widget.split != null || contactSummary == null) return;

    final alreadyAdded = _participants.any(
      (participant) => participant.contact.id == contactSummary.contact.id,
    );
    if (alreadyAdded) return;

    await _addContactAsParticipant(contactSummary.contact);
  }

  void _initializeBillsFromSplit(SplitExpenseModel split) {
    final bills = split.bills ?? const <SplitBillModel>[];
    final gst = bills
        .where((bill) => bill.kind == SplitBillModel.gstKind)
        .firstOrNull;
    if (gst != null) {
      _gstBillId = gst.id;
      _gstController.text = gst.amount.toStringAsFixed(2);
    }
    if (bills.isNotEmpty) {
      _bills.addAll(
        bills.where((bill) => bill.kind != SplitBillModel.gstKind).map((bill) {
          ContactModel? paidByContact;
          if (!bill.paidByUser && bill.paidByContactId != null) {
            for (final participant in _participants) {
              if (participant.contact.id == bill.paidByContactId) {
                paidByContact = participant.contact;
                break;
              }
            }
            paidByContact ??= ContactModel(
              id: bill.paidByContactId,
              name: bill.paidByContactName ?? '-',
            );
          }

          return BillData(
            id: bill.id,
            title: bill.title,
            kind: bill.kind,
            amount: bill.amount,
            paidByUser: bill.paidByUser || paidByContact == null,
            paidByContact: paidByContact,
            date: bill.date,
            note: bill.note,
            splitEqually: bill.splitEqually,
            everyoneSelection: bill.everyoneSelection,
            shares: bill.shares,
          );
        }),
      );
      _syncParticipantPaymentsFromBills();
      return;
    }

    if (split.paidByUser > SplitSettlementCalculator.tolerance) {
      _bills.add(
        BillData(
          title: split.title,
          amount: split.paidByUser,
          paidByUser: true,
          date: split.date,
          note: split.description,
        ),
      );
    }

    for (final participant in _participants) {
      if (participant.expensePaid <= SplitSettlementCalculator.tolerance) {
        continue;
      }
      _bills.add(
        BillData(
          title: split.title,
          amount: participant.expensePaid,
          paidByUser: false,
          paidByContact: participant.contact,
          date: split.date,
          note: split.description,
        ),
      );
    }

    if (_bills.isEmpty &&
        split.totalAmount > SplitSettlementCalculator.tolerance) {
      _bills.add(
        BillData(
          title: split.title,
          amount: split.totalAmount,
          paidByUser: true,
          date: split.date,
          note: split.description,
        ),
      );
    }

    _syncParticipantPaymentsFromBills();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _discountController.dispose();
    _gstController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEditing = widget.split != null;
    final tr = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? tr.editSplitExpense : tr.splitExpense),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: FilledButton(
          onPressed: _saving ? null : _saveSplit,
          child: Text(isEditing ? tr.updateSplit : tr.createSplit),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      AppListAvatar(
                        label: tr.splitExpense,
                        centerIcon: Icons.pie_chart_rounded,
                        indicatorIcon: Icons.group_rounded,
                        indicatorColor: Theme.of(context).colorScheme.secondary,
                        size: 34,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr.splitExpense,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr.shareCostsWithFriends,
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 9),

              _buildComposerSection(
                context,
                icon: Icons.receipt_long_outlined,
                title: tr.splitDetails,
                child: Column(
                  children: [
                    CustomTextField(
                      controller: _titleController,
                      labelText: tr.titleRequired,
                      hintText: tr.egDinnerAtRestaurant,
                      prefixIcon: Icons.title_rounded,
                      isDense: true,
                      textCapitalization: TextCapitalization.words,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return tr.pleaseEnterTitle;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    AppDateField(
                      labelText: tr.dateRequired,
                      valueText: DateFormat(
                        AppConstants.dateFormat,
                      ).format(_selectedDate),
                      onTap: () => _selectDate(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 9),

              if (_isPerBill) ...[
                _buildCompactPeopleSection(tr),
                const SizedBox(height: 9),
                _buildBillsSection(context, tr),
              ] else ...[
                _buildBillsSection(context, tr),
                const SizedBox(height: 9),
                _buildComposerSection(
                  context,
                  icon: Icons.calculate_rounded,
                  title: tr.splitMethod,
                  child: _buildCompactSwitchRow(
                    title: tr.splitEqually,
                    subtitle: tr.divideAmountEvenlyAmongAll,
                    value: _splitEqually,
                    onChanged: (value) {
                      setState(() {
                        _splitEqually = value;
                        if (value) _calculateShares();
                      });
                    },
                  ),
                ),
                const SizedBox(height: 9),
                _buildParticipantsHeader(context, tr),
                const SizedBox(height: 6),
                if (_participants.isEmpty)
                  AppDialogNotice(
                    color: AppTheme.warningColor,
                    child: Row(
                      children: [
                        Icon(
                          Icons.group_add_rounded,
                          size: 20,
                          color: AppTheme.warningColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr.noParticipantsAdded,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tr.addAtLeastOnePerson,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: [
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _participants.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 5),
                        itemBuilder: (context, index) {
                          final participant = _participants[index];
                          return _buildParticipantCard(
                            participant,
                            index,
                            isDark,
                          );
                        },
                      ),

                      if (_participants.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SplitUserShareSummary(
                          title: tr.yourShare,
                          amount: CurrencyFormatter.format(
                            _calculateCurrentUserShare(),
                          ),
                          subtitle: _splitEqually
                              ? '${tr.splitEqually} • ${_participants.length + 1} ${tr.peopleSmall}'
                              : tr.yourCalculatedShareHelp(
                                  CurrencyFormatter.format(_totalAmount),
                                  CurrencyFormatter.format(
                                    _calculateTotalShares(),
                                  ),
                                ),
                          color: Theme.of(context).colorScheme.secondary,
                        ),
                      ],
                    ],
                  ),
              ],

              if (_participants.isNotEmpty) ...[
                const SizedBox(height: 7),
                GroupPaymentCoverageSummary(
                  totalAmount: _totalAmount,
                  paidByUser: _paidByUser,
                  paidByOthers: _totalPaidByParticipants,
                ),
              ],

              if (_canUseSettlementRoute) ...[
                const SizedBox(height: 9),
                _buildSettlementRouteSection(isDark),
              ],

              const SizedBox(height: 9),

              _buildComposerSection(
                context,
                icon: Icons.notes_outlined,
                title: 'Note',
                child: CustomTextField(
                  controller: _descriptionController,
                  labelText: tr.descriptionOptional,
                  prefixIcon: Icons.notes_rounded,
                  hintText: tr.whatWasThisExpenseFor,
                  isDense: true,
                  maxLines: 4,
                  maxLength: 200,
                ),
              ),
              const SizedBox(height: 8),
              ReceiptAttachmentEditor(
                existing: _existingReceipt,
                draft: _receiptDraft,
                removeExisting: _removeExistingReceipt,
                onDraftChanged: (draft) =>
                    setState(() => _receiptDraft = draft),
                onRemoveExisting: () =>
                    setState(() => _removeExistingReceipt = true),
                onUndoRemoveExisting: () =>
                    setState(() => _removeExistingReceipt = false),
              ),
              const SizedBox(height: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposerSection(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = colorScheme.secondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.18 : 0.1),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 12.5, color: accentColor),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        child,
      ],
    );
  }

  Widget _buildBillsSection(BuildContext context, AppLocalizations tr) {
    final colorScheme = Theme.of(context).colorScheme;

    return _buildComposerSection(
      context,
      icon: Icons.receipt_long_rounded,
      title: tr.splitBills,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr.splitBillsHelp,
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _isPerBill && _participants.isEmpty
                    ? null
                    : () => _showBillSheet(),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(tr.addBill),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (_bills.isEmpty)
            AppDialogNotice(
              color: AppTheme.warningColor,
              child: Row(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 20,
                    color: AppTheme.warningColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr.noBillsAdded,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr.addAtLeastOneBill,
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
            ListView.separated(
              key: const ValueKey('group-bills-list'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _bills.length,
              separatorBuilder: (context, index) => const SizedBox(height: 5),
              itemBuilder: (context, index) =>
                  _buildBillTile(_bills[index], index),
            ),
            const SizedBox(height: 7),
            if (_isPerBill)
              _buildBillSummary(context, tr)
            else
              _buildBillTotalSummary(context, tr),
          ],
        ],
      ),
    );
  }

  Widget _buildBillTile(BillData bill, int index) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final payerName = bill.paidByUser
        ? tr.you
        : (bill.paidByContact?.name ?? tr.unknown);
    final payerText = '${tr.paidBy}: $payerName';
    final amountText = CurrencyFormatter.format(bill.amount);
    final sharingText = _isPerBill && bill.shares.isNotEmpty
        ? tr.sharingPeople(
            bill.shares
                .map((share) {
                  if (share.contactId == null) return tr.you;
                  for (final participant in _participants) {
                    if (participant.contact.id == share.contactId) {
                      return participant.contact.name;
                    }
                  }
                  return tr.unknown;
                })
                .join(', '),
          )
        : null;
    final amountStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w800,
      color: colorScheme.onSurface,
    );
    final secondaryStyle = TextStyle(
      fontSize: 10,
      color: colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
    );
    final sharingStyle = TextStyle(
      fontSize: 10.5,
      color: colorScheme.onSurfaceVariant,
    );
    final removeButton = IconButton(
      key: ValueKey('remove-group-bill-$index'),
      tooltip: tr.removeBill(bill.title),
      icon: const Icon(Icons.close_rounded, size: 18),
      color: colorScheme.error,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      onPressed: () {
        setState(() {
          _bills.removeAt(index);
          _syncParticipantPaymentsFromBills();
          if (_isPerBill) {
            _recalculatePerBillShares();
          } else if (_splitEqually) {
            _calculateShares();
          }
        });
      },
    );

    return Material(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showBillSheet(bill: bill, index: index),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final amountPainter = TextPainter(
                text: TextSpan(text: amountText, style: amountStyle),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              final amountWidth = amountPainter.width;
              amountPainter.dispose();
              final contentWidth = constraints.maxWidth - 52;
              final stacked =
                  contentWidth < 248 ||
                  MediaQuery.textScalerOf(context).scale(13) > 18 ||
                  amountWidth > (contentWidth - 16) * 0.45;

              Widget detailText(
                String value,
                TextStyle style, {
                int? maxLines,
              }) => Tooltip(
                message: value,
                child: Text(
                  value,
                  maxLines: maxLines,
                  overflow: maxLines == null ? null : TextOverflow.ellipsis,
                  style: style,
                ),
              );

              final title = detailText(
                bill.title,
                TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface,
                ),
                maxLines: 1,
              );
              final sharing = sharingText == null
                  ? null
                  : detailText(sharingText, sharingStyle, maxLines: 2);
              final amount = Text(amountText, style: amountStyle);
              final payer = detailText(payerText, secondaryStyle, maxLines: 1);
              Widget identityRow() => Row(
                children: [
                  Flexible(flex: 3, child: title),
                  const SizedBox(width: 10),
                  ExcludeSemantics(
                    child: Text(
                      '·',
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(flex: 2, child: payer),
                ],
              );

              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        identityRow(),
                        if (stacked)
                          Align(
                            alignment: Alignment.centerRight,
                            child: amount,
                          ),
                        if (sharing != null) ...[
                          const SizedBox(height: 3),
                          sharing,
                        ],
                      ],
                    ),
                  ),
                  if (!stacked) ...[const SizedBox(width: 8), amount],
                  const SizedBox(width: 4),
                  removeButton,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBillTotalSummary(BuildContext context, AppLocalizations tr) {
    final colorScheme = Theme.of(context).colorScheme;
    final total = CurrencyFormatter.format(_itemSubtotal);
    final amountStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w900,
      color: colorScheme.onSurface,
    );

    return AppDialogNotice(
      color: AppTheme.splitColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final amountPainter = TextPainter(
            text: TextSpan(text: total, style: amountStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final amountWidth = amountPainter.width;
          amountPainter.dispose();
          final label = Text(
            tr.billsTotal,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          );
          final leading = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.summarize_outlined,
                size: 18,
                color: AppTheme.splitColor,
              ),
              const SizedBox(width: 9),
              label,
            ],
          );
          final Widget totalRow;
          if (amountWidth > constraints.maxWidth * 0.45) {
            totalRow = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                leading,
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(total, style: amountStyle),
                ),
              ],
            );
          } else {
            totalRow = Row(
              children: [
                Icon(
                  Icons.summarize_outlined,
                  size: 18,
                  color: AppTheme.splitColor,
                ),
                const SizedBox(width: 9),
                Expanded(child: label),
                Text(total, style: amountStyle),
              ],
            );
          }
          return totalRow;
        },
      ),
    );
  }

  Widget _buildBillSummary(BuildContext context, AppLocalizations tr) {
    final receiptPreview = _receiptPreview;
    final receiptError = receiptPreview == null ? _receiptError : null;
    final breakdown = receiptPreview == null
        ? null
        : SplitReceiptBreakdown.fromReceipt(
            receiptPreview.split,
            receiptPreview.bills,
            receiptPreview.participants,
          );
    final payerIds = _bills
        .map((bill) => bill.paidByUser ? null : bill.paidByContact?.id)
        .toSet();
    final hasAdjustment = _discountInput > 0 || _gstPaise > 0;
    final colorScheme = Theme.of(context).colorScheme;
    return AppDialogNotice(
      key: const ValueKey('group-bill-summary'),
      color: AppTheme.splitColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr.billSummary,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                key: const ValueKey('group-summary-info'),
                tooltip: tr.receiptAdjustmentsHelp,
                icon: const Icon(Icons.info_outline_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(tr.billSummary),
                    content: Text(tr.receiptAdjustmentsHelp),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: Text(tr.ok),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          _buildSummaryAmountRow(
            tr.itemsSubtotal,
            CurrencyFormatter.format(_itemSubtotal),
          ),
          const SizedBox(height: 3),
          _buildDiscountSummaryRow(tr, receiptPreview),
          const SizedBox(height: 3),
          _buildGstSummaryRow(tr),
          if (hasAdjustment && payerIds.length > 1) ...[
            const SizedBox(height: 8),
            _buildCheckoutPayerRow(tr),
          ],
          const Divider(height: 17),
          _buildSummaryAmountRow(
            tr.totalAmount,
            receiptPreview == null
                ? '—'
                : CurrencyFormatter.format(receiptPreview.split.totalAmount),
            strong: true,
          ),
          if (receiptError != null) ...[
            const SizedBox(height: 5),
            Text(receiptError, style: TextStyle(color: colorScheme.error)),
          ],
          if (receiptPreview != null) ...[
            const SizedBox(height: 7),
            Text(
              tr.shareAmount,
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 2),
            _buildCompactShareGrid(tr, receiptPreview),
            if (breakdown != null)
              SplitReceiptShareBreakdown(
                rows: breakdown,
                participantNames: {
                  for (final person in _participants)
                    if (person.contact.id != null)
                      person.contact.id!: person.contact.name,
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryAmountRow(
    String label,
    String amount, {
    bool strong = false,
  }) {
    final style = strong
        ? Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)
        : Theme.of(context).textTheme.bodyMedium;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.55),
            child: Text(
              amount,
              textAlign: TextAlign.end,
              style: style?.copyWith(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscountSummaryRow(
    AppLocalizations tr,
    SplitReceiptResult? receiptPreview,
  ) {
    final active = _discountInput > 0;
    final calculated = receiptPreview?.split.discountAmountPaise;
    final value = active
        ? calculated == null
              ? '—'
              : '-${CurrencyFormatter.format(SplitBillAllocation.toRupees(calculated))}'
        : '+ ${tr.add}';
    final rate = active && _discountMode == SplitExpenseModel.discountPercent
        ? '${(_discountInput / 100).toStringAsFixed(_discountInput % 100 == 0 ? 0 : 2)}%'
        : null;
    return _buildTappableSummaryRow(
      key: ValueKey(active ? 'group-edit-discount' : 'group-add-discount'),
      label: tr.discountAmount,
      value: value,
      subtitle: rate,
      isEmpty: !active,
      semanticLabel: active ? '${tr.discountAmount}: $value' : tr.addDiscount,
      onTap: () => _showAdjustmentDialog(isDiscount: true),
    );
  }

  Widget _buildGstSummaryRow(AppLocalizations tr) {
    final active = _gstPaise > 0;
    final value = active
        ? '+${CurrencyFormatter.format(SplitBillAllocation.toRupees(_gstPaise))}'
        : '+ ${tr.add}';
    return _buildTappableSummaryRow(
      key: ValueKey(active ? 'group-edit-gst' : 'group-add-gst'),
      label: tr.gstAmount,
      value: value,
      isEmpty: !active,
      semanticLabel: active ? '${tr.gstAmount}: $value' : tr.addGst,
      onTap: () => _showAdjustmentDialog(isDiscount: false),
    );
  }

  Widget _buildTappableSummaryRow({
    required Key key,
    required String label,
    required String value,
    required String semanticLabel,
    required VoidCallback onTap,
    String? subtitle,
    bool isEmpty = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) => ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 35),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(label),
                            if (!isEmpty)
                              Icon(
                                Icons.edit_outlined,
                                size: 14,
                                color: colorScheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.55,
                    ),
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: isEmpty
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAdjustmentDialog({required bool isDiscount}) async {
    final tr = AppLocalizations.of(context)!;
    final payerIds = _bills
        .map((bill) => bill.paidByUser ? null : bill.paidByContact?.id)
        .toSet();
    final requiresPayer = payerIds.length > 1;
    final result = await showDialog<ReceiptAdjustmentResult>(
      context: context,
      builder: (_) => ReceiptAdjustmentDialog(
        isDiscount: isDiscount,
        initialInput: isDiscount ? _discountInput : _gstPaise,
        initialMode: _discountMode,
        initialPayerContactId: _checkoutPayerContactId,
        initialPayerChosen: _checkoutPayerChosen,
        requirePayer: requiresPayer,
        showOldGstReminder:
            !isDiscount && widget.split != null && _gstBillId == null,
        payerOptions: [
          ReceiptPayerOption(null, tr.you),
          for (final person in _participants)
            if (person.contact.id != null)
              ReceiptPayerOption(person.contact.id, person.contact.name),
        ],
        validate: (input, mode, payerId, payerChosen) {
          try {
            _createReceipt(
              discountModeOverride: isDiscount ? mode : null,
              discountInputOverride: isDiscount ? input : null,
              gstPaiseOverride: isDiscount ? null : input,
              checkoutPayerContactIdOverride: payerId,
              overrideCheckoutPayer: true,
              checkoutPayerChosenOverride: payerChosen,
            );
            return null;
          } on FormatException catch (error) {
            return error.message;
          }
        },
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (isDiscount) {
        _discountMode = result.discountMode;
        _discountController.text = result.input == 0
            ? ''
            : (result.input / 100).toStringAsFixed(2);
      } else {
        _gstController.text = result.input == 0
            ? ''
            : SplitBillAllocation.toRupees(result.input).toStringAsFixed(2);
      }
      if (requiresPayer) {
        _checkoutPayerChosen = result.checkoutPayerChosen;
        _checkoutPayerContactId = result.checkoutPayerContactId;
      } else {
        _checkoutPayerChosen = false;
        _checkoutPayerContactId = null;
      }
      if (_discountInput == 0 && _gstPaise == 0) {
        _checkoutPayerChosen = false;
        _checkoutPayerContactId = null;
      }
      _recalculatePerBillShares();
    });
  }

  Widget _buildCheckoutPayerRow(AppLocalizations tr) {
    String value = tr.selectPayer;
    if (_checkoutPayerChosen) {
      if (_checkoutPayerContactId == null) {
        value = tr.you;
      } else {
        for (final person in _participants) {
          if (person.contact.id == _checkoutPayerContactId) {
            value = person.contact.name;
            break;
          }
        }
      }
    }
    return _buildTappableSummaryRow(
      key: const ValueKey('group-checkout-payer'),
      label: tr.checkoutPayer,
      value: value,
      isEmpty: !_checkoutPayerChosen,
      semanticLabel: '${tr.checkoutPayer}: $value',
      onTap: _showCheckoutPayerDialog,
    );
  }

  Future<void> _showCheckoutPayerDialog() async {
    final tr = AppLocalizations.of(context)!;
    String? dialogError;
    final options = [
      ReceiptPayerOption(null, tr.you),
      for (final person in _participants)
        if (person.contact.id != null)
          ReceiptPayerOption(person.contact.id, person.contact.name),
    ];
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(tr.checkoutPayer),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dialogError != null)
                Text(
                  dialogError!,
                  style: TextStyle(
                    color: Theme.of(dialogContext).colorScheme.error,
                  ),
                ),
              for (final option in options)
                ListTile(
                  title: Text(option.name),
                  onTap: () {
                    try {
                      _createReceipt(
                        checkoutPayerContactIdOverride: option.contactId,
                        overrideCheckoutPayer: true,
                        checkoutPayerChosenOverride: true,
                      );
                      Navigator.pop(dialogContext, option.key);
                    } on FormatException catch (error) {
                      setDialogState(() => dialogError = error.message);
                    }
                  },
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr.cancel),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _checkoutPayerChosen = true;
      _checkoutPayerContactId = selected == 'you'
          ? null
          : int.parse(selected.substring('contact:'.length));
      _recalculatePerBillShares();
    });
  }

  Widget _buildParticipantsHeader(BuildContext context, AppLocalizations tr) {
    final colorScheme = Theme.of(context).colorScheme;
    final countColor = _participants.isEmpty
        ? AppTheme.warningColor
        : colorScheme.secondary;
    final icon = Container(
      width: 21,
      height: 21,
      decoration: BoxDecoration(
        color: countColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(Icons.group_outlined, size: 12.5, color: countColor),
    );
    final count = AppPillBadge(
      label: '${_participants.length}',
      color: countColor,
      fontSize: 10,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    );
    final addButton = FilledButton.icon(
      onPressed: _addParticipant,
      icon: const Icon(Icons.person_add_rounded, size: 15),
      label: Text(tr.add),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 32),
        visualDensity: VisualDensity.compact,
      ),
    );
    Widget heading() => Row(
      children: [
        icon,
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            tr.participants,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 7),
        count,
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 320 ||
            MediaQuery.textScalerOf(context).scale(12) > 17) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(),
              Align(alignment: Alignment.centerRight, child: addButton),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading()),
            const SizedBox(width: 8),
            addButton,
          ],
        );
      },
    );
  }

  static String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    final first = words.first.characters.first;
    final last = words.length > 1
        ? words.last.characters.first
        : words.first.characters.take(2).join();
    return (words.length > 1 ? '$first$last' : last).toUpperCase();
  }

  Widget _buildCompactPeopleSection(AppLocalizations tr) {
    final color = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildParticipantsHeader(context, tr),
        const SizedBox(height: 8),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            Tooltip(
              message: tr.you,
              child: Semantics(
                label: tr.you,
                child: AppListAvatar(
                  label: tr.you,
                  fallbackText: 'ME',
                  size: 43,
                ),
              ),
            ),
            for (var index = 0; index < _participants.length; index++)
              Tooltip(
                message: tr.removePersonFromGroup(
                  _participants[index].contact.name,
                ),
                child: InkWell(
                  onTap: () => _removeParticipant(index),
                  borderRadius: BorderRadius.circular(12),
                  child: Semantics(
                    button: true,
                    label: tr.removePersonFromGroup(
                      _participants[index].contact.name,
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AppListAvatar(
                          label: _participants[index].contact.name,
                          fallbackText: _initials(
                            _participants[index].contact.name,
                          ),
                          avatar: _participants[index].contact.avatar,
                          size: 43,
                        ),
                        Positioned(
                          right: -4,
                          top: -4,
                          child: CircleAvatar(
                            radius: 8,
                            backgroundColor: color.error,
                            child: const Icon(
                              Icons.close,
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_participants.isEmpty) ...[
          const SizedBox(height: 8),
          Text(tr.addAtLeastOnePerson, style: TextStyle(color: color.error)),
        ],
      ],
    );
  }

  Widget _buildCompactShareGrid(
    AppLocalizations tr,
    SplitReceiptResult receipt,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final participantSharePaise = receipt.participants.fold<int>(
      0,
      (sum, person) => sum + SplitBillAllocation.toPaise(person.shareAmount),
    );
    final userSharePaise =
        SplitBillAllocation.toPaise(receipt.split.totalAmount) -
        participantSharePaise;
    final entries = <MapEntry<String, double>>[
      MapEntry(tr.you, SplitBillAllocation.toRupees(userSharePaise)),
      for (var index = 0; index < _participants.length; index++)
        MapEntry(
          _participants[index].contact.name,
          receipt.participants[index].shareAmount,
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final twoColumnWidth = (constraints.maxWidth - spacing) / 2;
        final textScaler = MediaQuery.textScalerOf(context);
        final minimumNameWidth = textScaler.scale(11.5) * 3.5;
        final fitsTwoColumns =
            twoColumnWidth >= 100 &&
            textScaler.scale(11.5) <= 18 &&
            entries.every((entry) {
              final amountPainter = TextPainter(
                text: TextSpan(
                  text: CurrencyFormatter.format(entry.value),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                textDirection: Directionality.of(context),
                textScaler: textScaler,
                maxLines: 1,
              )..layout();
              final amountWidth = amountPainter.width;
              amountPainter.dispose();
              return amountWidth + minimumNameWidth + 5 <= twoColumnWidth;
            });
        final cellWidth = fitsTwoColumns
            ? twoColumnWidth
            : constraints.maxWidth;
        final grid = Wrap(
          key: const ValueKey('group-share-summary'),
          spacing: spacing,
          runSpacing: 2,
          children: [
            for (var index = 0; index < entries.length; index++)
              SizedBox(
                key: ValueKey('group-share-cell-$index'),
                width: cellWidth,
                child: _buildShareGridCell(
                  entries[index].key,
                  entries[index].value,
                  isUser: index == 0,
                ),
              ),
          ],
        );
        if (!fitsTwoColumns || entries.length < 2) return grid;
        return Stack(
          children: [
            grid,
            Positioned(
              top: 1,
              bottom: 1,
              left: (constraints.maxWidth - 1) / 2,
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('group-share-column-divider'),
                  width: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.65),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildShareGridCell(
    String name,
    double amount, {
    bool isUser = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final formattedAmount = CurrencyFormatter.format(amount);
    final nameStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: isUser ? FontWeight.w800 : FontWeight.w500,
      color: colorScheme.onSurface,
    );
    final amountStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: isUser ? FontWeight.w800 : FontWeight.w700,
      color: colorScheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final amountPainter = TextPainter(
            text: TextSpan(text: formattedAmount, style: amountStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final availableForName =
              constraints.maxWidth - amountPainter.width - 5;
          amountPainter.dispose();
          final stacked =
              availableForName <
              MediaQuery.textScalerOf(context).scale(11.5) * 3.5;
          final nameText = Tooltip(
            message: name,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nameStyle,
            ),
          );
          final amountText = Text(
            formattedAmount,
            textAlign: TextAlign.end,
            style: amountStyle,
          );

          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                nameText,
                Align(alignment: Alignment.centerRight, child: amountText),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: nameText),
              const SizedBox(width: 5),
              amountText,
            ],
          );
        },
      ),
    );
  }

  Widget _buildCompactSwitchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.07),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.15,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch.adaptive(
              value: value,
              activeThumbColor: colorScheme.secondary,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantCard(
    ParticipantData participant,
    int index,
    bool isDark,
  ) {
    final shareAmount = _splitEqually
        ? _calculateEqualShare()
        : participant.shareAmount;
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                AppListAvatar(
                  label: participant.contact.name,
                  avatar: participant.contact.avatar,
                  indicatorIcon: Icons.group_rounded,
                  indicatorColor: colorScheme.secondary,
                  size: 34,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        participant.contact.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: colorScheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (participant.contact.phone != null)
                        Text(
                          participant.contact.phone!,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: colorScheme.error,
                  style: IconButton.styleFrom(
                    backgroundColor: colorScheme.error.withValues(alpha: 0.08),
                    padding: const EdgeInsets.all(6),
                    minimumSize: const Size(32, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      if (_settlementMediatorContactId ==
                          participant.contact.id) {
                        _settlementRouteMode = AppConstants.splitRouteOptimized;
                        _settlementMediatorContactId = null;
                      }
                      for (final bill in _bills) {
                        if (!bill.paidByUser &&
                            bill.paidByContact?.id == participant.contact.id) {
                          bill.paidByUser = true;
                          bill.paidByContact = null;
                        }
                      }
                      _participants.removeAt(index);
                      _syncParticipantPaymentsFromBills();
                      if (!_canUseSettlementRoute) {
                        _settlementRouteMode = AppConstants.splitRouteOptimized;
                        _settlementMediatorContactId = null;
                      }
                      if (_splitEqually) {
                        _calculateShares();
                      }
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  child: _splitEqually
                      ? _buildReadonlyAmountTile(
                          labelText: tr.shareAmount,
                          value: shareAmount,
                        )
                      : _buildParticipantAmountField(
                          key: ValueKey('share-${participant.contact.id}'),
                          labelText: tr.shareAmount,
                          initialValue: participant.shareAmount,
                          validator: (value) {
                            final amount = double.tryParse(value ?? '') ?? 0;
                            if (amount < 0) return tr.invalid;
                            final totalAmount = _totalAmount;
                            if (totalAmount <= 0) return null;
                            final otherShares = _participants
                                .asMap()
                                .entries
                                .where((entry) => entry.key != index)
                                .fold<double>(
                                  0,
                                  (sum, entry) => sum + entry.value.shareAmount,
                                );
                            if (otherShares + amount > totalAmount + 0.01) {
                              return tr.totalSharesExceedTotal;
                            }
                            return null;
                          },
                          onChanged: (amount) {
                            setState(() {
                              _participants[index].shareAmount = amount;
                            });
                          },
                          isDark: isDark,
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildReadonlyAmountTile(
                    labelText: tr.paidDuringBill,
                    value: participant.expensePaid,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadonlyAmountTile({
    required String labelText,
    required double value,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return InputDecorator(
      decoration: InputDecoration(
        labelText: labelText,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      ),
      child: Text(
        CurrencyFormatter.format(value),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface,
          height: 1.15,
        ),
      ),
    );
  }

  Widget _buildSettlementRouteSection(bool isDark) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final previewSteps = _buildSettlementRoutePreview(tr);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.route_rounded, size: 16, color: AppTheme.splitColor),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    tr.settlementRoute,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              tr.routeThroughTrustedPerson,
              style: TextStyle(
                fontSize: 11,
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildRouteChoiceChip(
                    label: tr.optimizedRoute,
                    icon: Icons.auto_awesome_rounded,
                    isSelected:
                        _settlementRouteMode ==
                        AppConstants.splitRouteOptimized,
                    onSelected: () => setState(() {
                      _settlementRouteMode = AppConstants.splitRouteOptimized;
                      _settlementMediatorContactId = null;
                    }),
                  ),
                  const SizedBox(width: 6),
                  _buildRouteChoiceChip(
                    label: tr.you,
                    icon: Icons.person_pin_circle_rounded,
                    isSelected:
                        _settlementRouteMode ==
                            AppConstants.splitRouteMediator &&
                        _settlementMediatorContactId == null,
                    onSelected: () => setState(() {
                      _settlementRouteMode = AppConstants.splitRouteMediator;
                      _settlementMediatorContactId = null;
                    }),
                  ),
                  const SizedBox(width: 8),
                  ..._participants.map(
                    (participant) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _buildRouteChoiceChip(
                        label: participant.contact.name,
                        icon: Icons.person_pin_circle_rounded,
                        isSelected:
                            _settlementRouteMode ==
                                AppConstants.splitRouteMediator &&
                            _settlementMediatorContactId ==
                                participant.contact.id,
                        onSelected: () => setState(() {
                          _settlementRouteMode =
                              AppConstants.splitRouteMediator;
                          _settlementMediatorContactId = participant.contact.id;
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (previewSteps.isNotEmpty) ...[
              const SizedBox(height: 8),
              AppDialogNotice(
                color: AppTheme.splitColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...previewSteps.map(_buildRoutePreviewRow),
                    const SizedBox(height: 3),
                    Text(
                      tr.routePlanOnly,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                        height: 1.25,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRouteChoiceChip({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onSelected,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: isSelected
          ? AppTheme.splitColor
          : colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onSelected,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? AppTheme.splitColor
                  : colorScheme.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSelected ? Icons.check_circle_rounded : icon,
                size: 15,
                color: isSelected ? Colors.white : AppTheme.splitColor,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoutePreviewRow(_SettlementRouteStep step) {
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
            CurrencyFormatter.format(step.amount),
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.splitColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  List<_SettlementRouteStep> _buildSettlementRoutePreview(AppLocalizations tr) {
    if (_isPerBill && _receiptPreview == null) return [];
    final totalAmount = _totalAmount;
    if (totalAmount <= 0 || _participants.isEmpty) return [];

    final split = SplitExpenseModel(
      title: _titleController.text.trim().isEmpty
          ? tr.splitExpense
          : _titleController.text.trim(),
      totalAmount: totalAmount,
      paidByUser: _paidByUser,
      date: _selectedDate,
      status: AppConstants.statusPending,
    );

    final participants = _participants.map((p) {
      return SplitParticipantModel(
        splitId: widget.split?.id ?? 0,
        contactId: p.contact.id ?? 0,
        shareAmount: p.shareAmount,
        expensePaid: p.expensePaid,
        paid: p.paidAmount,
        status: AppConstants.statusPending,
        contactName: p.contact.name,
      );
    }).toList();

    final settlements =
        SplitSettlementCalculator.calculate(
          split,
          participants,
          userName: tr.you,
          unknownName: tr.unknown,
        ).where((settlement) {
          return settlement.remainingAmount >
              SplitSettlementCalculator.tolerance;
        }).toList();

    if (_settlementRouteMode == AppConstants.splitRouteOptimized) {
      return settlements.map((settlement) {
        final participantName =
            settlement.participant.contactName ?? tr.unknown;
        final debtorName = settlement.participantOwes
            ? participantName
            : tr.you;
        final creditorName = settlement.participantOwes
            ? settlement.counterpartyName
            : participantName;
        return _SettlementRouteStep(
          fromName: debtorName,
          toName: creditorName,
          amount: settlement.remainingAmount,
        );
      }).toList();
    }

    var mediatorName = tr.you;
    if (_settlementMediatorContactId != null) {
      mediatorName = tr.unknown;
      for (final participant in _participants) {
        if (participant.contact.id == _settlementMediatorContactId) {
          mediatorName = participant.contact.name;
          break;
        }
      }
    }

    return _buildMediatedRouteSteps(settlements, mediatorName, tr);
  }

  List<_SettlementRouteStep> _buildMediatedRouteSteps(
    List<SplitSettlementResult> settlements,
    String mediatorName,
    AppLocalizations tr,
  ) {
    final totalsByRoute = <String, _SettlementRouteStep>{};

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

    for (final settlement in settlements) {
      final amount = settlement.remainingAmount;
      final participantName = settlement.participant.contactName ?? tr.unknown;
      final debtorName = settlement.participantOwes ? participantName : tr.you;
      final creditorName = settlement.participantOwes
          ? settlement.counterpartyName
          : participantName;

      if (debtorName == mediatorName || creditorName == mediatorName) {
        addStep(debtorName, creditorName, amount);
      } else {
        addStep(debtorName, mediatorName, amount);
        addStep(mediatorName, creditorName, amount);
      }
    }

    return totalsByRoute.values.toList()..sort((a, b) {
      final fromCompare = a.fromName.compareTo(b.fromName);
      if (fromCompare != 0) return fromCompare;
      return a.toName.compareTo(b.toName);
    });
  }

  Widget _buildParticipantAmountField({
    required Key key,
    required String labelText,
    required double initialValue,
    String? Function(String?)? validator,
    required ValueChanged<double> onChanged,
    required bool isDark,
  }) {
    return TextFormField(
      key: key,
      initialValue: initialValue == 0 ? '' : initialValue.toStringAsFixed(2),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: labelText,
        prefixText: '₹ ',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      ),
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
      ],
      validator: validator,
      onChanged: (value) {
        onChanged(double.tryParse(value) ?? 0);
      },
    );
  }

  double _calculateEqualShare() {
    if (_totalAmount <= 0 || _participants.isEmpty) {
      return 0;
    }

    // Include user + participants
    final totalPeople = _participants.length + 1;

    return _totalAmount / totalPeople;
  }

  void _calculateShares() {
    final shareAmount = _calculateEqualShare();
    for (var participant in _participants) {
      participant.shareAmount = shareAmount;
    }
  }

  void _recalculatePerBillShares() {
    for (final bill in _bills) {
      if (bill.splitEqually) {
        bill.shares = SplitBillAllocation.equalShares(
          SplitBillAllocation.toPaise(bill.amount),
          bill.shares.map((share) => share.contactId),
        );
      }
    }
    final preview = _receiptPreview;
    if (preview == null) return;
    for (var index = 0; index < _participants.length; index++) {
      _participants[index].shareAmount =
          preview.participants[index].shareAmount;
      _participants[index].expensePaid =
          preview.participants[index].expensePaid;
    }
  }

  Future<void> _removeParticipant(int index) async {
    if (_participants.length == 1) {
      showFailureSnackbar(
        context,
        AppLocalizations.of(context)!.pleaseAddAtLeastOneParticipant,
      );
      return;
    }
    final participant = _participants[index];
    final id = participant.contact.id;
    if (id == null) return;
    final affected = _bills.where((bill) {
      if (!bill.paidByUser && bill.paidByContact?.id == id) return true;
      final included = bill.shares.any((share) => share.contactId == id);
      return included && (!bill.splitEqually || bill.shares.length == 1);
    }).toList();
    if (affected.isNotEmpty) {
      if (!mounted) return;
      final tr = AppLocalizations.of(context)!;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr.reviewBillsFirst),
          content: Text(
            tr.reviewBillsForPerson(
              participant.contact.name,
              affected.map((bill) => bill.title).join(', '),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr.ok),
            ),
          ],
        ),
      );
      return;
    }
    setState(() {
      for (final bill in _bills) {
        bill.shares = bill.shares
            .where((share) => share.contactId != id)
            .toList();
      }
      _participants.removeAt(index);
      if (_checkoutPayerChosen && _checkoutPayerContactId == id) {
        _checkoutPayerChosen = false;
        _checkoutPayerContactId = null;
      }
      if (_settlementMediatorContactId == id) {
        _settlementRouteMode = AppConstants.splitRouteOptimized;
        _settlementMediatorContactId = null;
      }
      _recalculatePerBillShares();
      _syncParticipantPaymentsFromBills();
    });
  }

  double _calculateTotalShares() {
    return _participants.fold(0, (sum, p) => sum + p.shareAmount);
  }

  double _calculateCurrentUserShare() {
    return _totalAmount - _calculateTotalShares();
  }

  double get _totalAmount {
    return _isPerBill
        ? _receiptPreview?.split.totalAmount ?? _itemSubtotal
        : _itemSubtotal;
  }

  double get _itemSubtotal =>
      _bills.fold<double>(0, (sum, bill) => sum + bill.amount);

  int get _discountInput {
    final text = _discountController.text.trim();
    return text.isEmpty ? 0 : SplitBillAllocation.parsePaise(text) ?? -1;
  }

  int get _gstPaise {
    final text = _gstController.text.trim();
    return text.isEmpty ? 0 : SplitBillAllocation.parsePaise(text) ?? -1;
  }

  SplitReceiptResult _createReceipt({
    String? discountModeOverride,
    int? discountInputOverride,
    int? gstPaiseOverride,
    int? checkoutPayerContactIdOverride,
    bool overrideCheckoutPayer = false,
    bool? checkoutPayerChosenOverride,
  }) {
    final gst = gstPaiseOverride ?? _gstPaise;
    final discount = discountInputOverride ?? _discountInput;
    final payerChosen = checkoutPayerChosenOverride ?? _checkoutPayerChosen;
    if (gst < 0) throw const FormatException('Enter a valid GST amount.');
    final payers = _bills
        .map((bill) => bill.paidByUser ? null : bill.paidByContact?.id)
        .toSet();
    if ((discount > 0 || gst > 0) && payers.length > 1 && !payerChosen) {
      throw const FormatException('Choose who paid at checkout.');
    }
    final hasAdjustment = discount > 0 || gst > 0;
    final selectedPayer = overrideCheckoutPayer
        ? checkoutPayerContactIdOverride
        : _checkoutPayerContactId;
    final checkoutPayer = hasAdjustment
        ? payers.length == 1
              ? payers.single
              : selectedPayer
        : null;
    final split = SplitExpenseModel(
      id: widget.split?.id,
      title: _titleController.text.trim().isEmpty
          ? 'Group expense'
          : _titleController.text.trim(),
      totalAmount: 0,
      paidByUser: 0,
      date: _selectedDate,
      status: widget.split?.status ?? AppConstants.statusPending,
      allocationMode: SplitExpenseModel.perBillAllocation,
      discountMode: discountModeOverride ?? _discountMode,
      discountInput: discount,
      checkoutPayerContactId: checkoutPayer,
      checkoutPayerChosen: hasAdjustment && (payerChosen || payers.length == 1),
    );
    final bills = _bills
        .map((bill) => bill.toModel(widget.split?.id ?? 0, _selectedDate))
        .toList();
    if (gst > 0) {
      bills.add(
        SplitBillModel(
          id: _gstBillId,
          splitId: widget.split?.id ?? 0,
          title: 'GST',
          kind: SplitBillModel.gstKind,
          amount: SplitBillAllocation.toRupees(gst),
          paidByUser: checkoutPayer == null,
          paidByContactId: checkoutPayer,
          date: _selectedDate,
          splitEqually: false,
          shares: const [],
        ),
      );
    }
    final participants = _participants
        .map(
          (person) => SplitParticipantModel(
            splitId: widget.split?.id ?? 0,
            contactId: person.contact.id!,
            shareAmount: person.shareAmount,
            expensePaid: person.expensePaid,
            paid: person.paidAmount,
            status: AppConstants.statusPending,
          ),
        )
        .toList();
    return SplitReceiptAllocation.calculate(split, bills, participants);
  }

  SplitReceiptResult? get _receiptPreview {
    if (!_isPerBill || _bills.isEmpty || _participants.isEmpty) return null;
    try {
      return _createReceipt();
    } on FormatException {
      return null;
    }
  }

  String? get _receiptError {
    if (!_isPerBill || _bills.isEmpty || _participants.isEmpty) return null;
    try {
      _createReceipt();
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  double get _paidByUser {
    if (_isPerBill) return _receiptPreview?.split.paidByUser ?? 0;
    return _bills.fold<double>(
      0,
      (sum, bill) => bill.paidByUser ? sum + bill.amount : sum,
    );
  }

  bool get _canUseSettlementRoute => _participants.length >= 2;

  double get _totalPaidByParticipants {
    return _participants.fold<double>(
      0,
      (sum, participant) => sum + participant.expensePaid,
    );
  }

  void _syncParticipantPaymentsFromBills() {
    if (_isPerBill) {
      _recalculatePerBillShares();
      return;
    }
    for (final participant in _participants) {
      participant.expensePaid = _bills.fold<double>(0, (sum, bill) {
        if (bill.paidByUser) return sum;
        if (bill.paidByContact?.id != participant.contact.id) return sum;
        return sum + bill.amount;
      });
    }
  }

  Future<void> _showBillSheet({BillData? bill, int? index}) async {
    if (_isPerBill && _participants.isEmpty) {
      showFailureSnackbar(
        context,
        AppLocalizations.of(context)!.pleaseAddAtLeastOneParticipant,
      );
      return;
    }
    final splitTitle = index == null && _bills.isEmpty
        ? _titleController.text.trim()
        : '';
    final result = await showModalBottomSheet<BillData>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SplitBillSheet(
        bill: bill,
        isEditing: index != null,
        splitTitle: splitTitle,
        participants: _participants,
        selectedDate: _selectedDate,
        isPerBill: _isPerBill,
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      if (index == null) {
        _bills.add(result);
      } else {
        _bills[index] = result;
      }
      _syncParticipantPaymentsFromBills();
      if (_isPerBill) {
        _recalculatePerBillShares();
      } else if (_splitEqually) {
        _calculateShares();
      }
    });
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _addParticipant() async {
    final contactRepo = context.read<ContactRepository>();
    final contacts = await contactRepo.getContactsForPicker();
    if (!mounted) return;
    final savedById = <int, ContactModel>{
      for (final contact in contacts)
        if (contact.id != null) contact.id!: contact,
    };
    final currentContacts = _participants
        .map(
          (participant) =>
              savedById[participant.contact.id] ?? participant.contact,
        )
        .toList();

    final result = await showGroupParticipantPickerSheet(
      context: context,
      contacts: contacts,
      addedContactIds: contacts
          .where(
            (contact) => currentContacts.any(
              (current) => _matchesGroupContact(contact, current),
            ),
          )
          .map((contact) => contact.id)
          .whereType<int>()
          .toSet(),
    );

    if (result == null || !mounted) return;
    if (result.isSavedPeopleBatch) {
      _addSavedContactsAsParticipants(result.contacts, savedById);
    } else if (result.contacts.isNotEmpty) {
      await _addContactAsParticipant(result.contacts.single);
    }
  }

  void _addSavedContactsAsParticipants(
    List<ContactModel> contacts,
    Map<int, ContactModel> savedById,
  ) {
    final tr = AppLocalizations.of(context)!;
    if (contacts.any((contact) => contact.id == null)) {
      showFailureSnackbar(context, tr.failedToSave);
      return;
    }

    final uniqueContacts = <ContactModel>[];
    var skippedDuplicate = false;
    final currentContacts = _participants
        .map(
          (participant) =>
              savedById[participant.contact.id] ?? participant.contact,
        )
        .toList();
    for (final contact in contacts) {
      final alreadyPresent = currentContacts.any(
        (current) => _matchesGroupContact(contact, current),
      );
      final alreadyChosen = uniqueContacts.any(
        (chosen) => _matchesGroupContact(contact, chosen),
      );
      if (alreadyPresent || alreadyChosen) {
        skippedDuplicate = true;
      } else {
        uniqueContacts.add(contact);
      }
    }

    if (uniqueContacts.isEmpty) {
      showWarningSnackbar(context, tr.thisContactIsAlreadyAdded);
      return;
    }

    setState(() {
      for (final contact in uniqueContacts) {
        _participants.add(
          ParticipantData(
            contact: contact,
            shareAmount: _calculateEqualShare(),
            expensePaid: 0,
            paidAmount: 0,
          ),
        );
      }

      if (_isPerBill) {
        for (final bill in _bills) {
          if (!bill.everyoneSelection) continue;
          final existingIds = bill.shares
              .map((share) => share.contactId)
              .toSet();
          final newIds = uniqueContacts
              .map((contact) => contact.id!)
              .where((id) => !existingIds.contains(id))
              .toList();
          if (newIds.isEmpty) continue;
          bill.shares = bill.splitEqually
              ? SplitBillAllocation.equalShares(
                  SplitBillAllocation.toPaise(bill.amount),
                  [...bill.shares.map((share) => share.contactId), ...newIds],
                )
              : [
                  ...bill.shares,
                  for (final id in newIds)
                    SplitBillShareModel(contactId: id, amountPaise: 0),
                ];
        }
        _recalculatePerBillShares();
      } else if (_splitEqually) {
        _calculateShares();
      }
    });

    if (skippedDuplicate) {
      showWarningSnackbar(context, tr.thisContactIsAlreadyAdded);
    }
  }

  bool _matchesGroupContact(ContactModel contact, ContactModel other) {
    final phone = contact.phone?.trim() ?? '';
    final normalizedPhone = _normalizePhone(phone);
    final sameId = contact.id != null && other.id == contact.id;
    final samePhone =
        normalizedPhone.isNotEmpty &&
        _normalizePhone(other.phone ?? '') == normalizedPhone;
    final sameNameWithoutPhone =
        phone.isEmpty &&
        other.name.trim().toLowerCase() == contact.name.trim().toLowerCase();
    return sameId || samePhone || sameNameWithoutPhone;
  }

  Future<void> _addContactAsParticipant(ContactModel contact) async {
    final tr = AppLocalizations.of(context)!;
    ContactModel? savedContact;

    try {
      final contactRepo = context.read<ContactRepository>();
      final phoneToCheck = contact.phone?.trim() ?? '';
      final nameToCheck = contact.name.trim();
      final existsInList = _participants.any(
        (participant) => _matchesGroupContact(contact, participant.contact),
      );

      if (existsInList) {
        showWarningSnackbar(context, tr.thisContactIsAlreadyAdded);
        return;
      }

      if (phoneToCheck.isNotEmpty) {
        final existingContact = await _findExistingContactByPhone(
          contactRepo,
          phoneToCheck,
        );
        if (existingContact != null) {
          final namesDiffer =
              existingContact.name.trim().toLowerCase() !=
              nameToCheck.toLowerCase();
          if (namesDiffer) {
            if (!mounted) return;
            final shouldUseExisting = await _confirmUseExistingContact(
              existingContact,
            );
            if (!shouldUseExisting) return;
          }
          savedContact = existingContact;
        }
      }

      if (savedContact == null && phoneToCheck.isEmpty) {
        final existingContacts = await contactRepo.getAllContacts();
        for (final summary in existingContacts) {
          if (summary.contact.name.trim().toLowerCase() ==
              nameToCheck.toLowerCase()) {
            savedContact = summary.contact;
            break;
          }
        }
      }

      savedContact ??= contact;
      if (savedContact.id == null) {
        final newContactId = await contactRepo.createContact(savedContact);
        savedContact = savedContact.copyWith(id: newContactId);
      }

      if (_participants.any(
        (participant) =>
            _matchesGroupContact(savedContact!, participant.contact),
      )) {
        if (!mounted) return;
        showWarningSnackbar(context, tr.thisContactIsAlreadyAdded);
        return;
      }

      if (!mounted) return;
      setState(() {
        _participants.add(
          ParticipantData(
            contact: savedContact!,
            shareAmount: _calculateEqualShare(),
            expensePaid: 0,
            paidAmount: 0,
          ),
        );
        if (_isPerBill) {
          for (final bill in _bills) {
            if (bill.everyoneSelection) {
              final people = [
                ...bill.shares.map((s) => s.contactId),
                savedContact.id,
              ];
              bill.shares = bill.splitEqually
                  ? SplitBillAllocation.equalShares(
                      SplitBillAllocation.toPaise(bill.amount),
                      people,
                    )
                  : [
                      ...bill.shares,
                      SplitBillShareModel(
                        contactId: savedContact.id,
                        amountPaise: 0,
                      ),
                    ];
            }
          }
          _recalculatePerBillShares();
        } else if (_splitEqually) {
          _calculateShares();
        }
      });
    } catch (e) {
      if (!mounted) return;
      showFailureSnackbar(context, '${tr.failedToSave}: $e');
    }
  }

  String _normalizePhone(String phone) {
    return FormInputUtils.normalizePhone(phone);
  }

  Future<ContactModel?> _findExistingContactByPhone(
    ContactRepository contactRepo,
    String phone,
  ) async {
    final exactMatch = await contactRepo.getContactByPhone(phone);
    if (exactMatch != null) return exactMatch;

    final normalizedPhone = _normalizePhone(phone);
    if (normalizedPhone.isEmpty) return null;

    final existingContacts = await contactRepo.getAllContacts();
    for (final summary in existingContacts) {
      if (_normalizePhone(summary.contact.phone ?? '') == normalizedPhone) {
        return summary.contact;
      }
    }
    return null;
  }

  Future<bool> _confirmUseExistingContact(ContactModel existingContact) async {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AppDialogShell(
              icon: AppDialogIcon(
                icon: Icons.contact_phone_rounded,
                color: colorScheme.secondary,
              ),
              title: tr.phoneAlreadySavedTitle,
              content: [
                Text(
                  tr.phoneAlreadySavedMessage(existingContact.name),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              actions: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(tr.cancel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(tr.useExistingContact),
                  ),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> _saveSplit() async {
    final tr = AppLocalizations.of(context)!;
    if (_saving) return;
    if (_isPerBill) _recalculatePerBillShares();
    if (_formKey.currentState!.validate()) {
      if (_participants.isEmpty) {
        showFailureSnackbar(context, tr.pleaseAddAtLeastOneParticipant);
        return;
      }

      if (_bills.isEmpty) {
        showFailureSnackbar(context, tr.pleaseAddAtLeastOneBill);
        return;
      }

      SplitReceiptResult? receipt;
      if (_isPerBill) {
        try {
          receipt = _createReceipt();
        } on FormatException catch (error) {
          showFailureSnackbar(context, error.message);
          return;
        }
      }
      final totalAmount = receipt?.split.totalAmount ?? _totalAmount;
      final paidByUser = receipt?.split.paidByUser ?? _paidByUser;
      final totalPaidByParticipants = _totalPaidByParticipants;
      final totalPaidForExpense = paidByUser + totalPaidByParticipants;

      if (!_isPerBill && totalPaidForExpense > totalAmount + 0.01) {
        showFailureSnackbar(
          context,
          tr.paidTotalExceedsBills(
            CurrencyFormatter.format(totalPaidForExpense - totalAmount),
          ),
        );
        return;
      }

      if (!_isPerBill && (totalPaidForExpense - totalAmount).abs() > 0.01) {
        showFailureSnackbar(
          context,
          tr.billAmountStillUnassigned(
            CurrencyFormatter.format(totalAmount - totalPaidForExpense),
          ),
        );
        return;
      }

      // Validate shares if not split equally
      if (!_splitEqually) {
        final totalShares = _calculateTotalShares();
        final userShare = totalAmount - totalShares;

        if (userShare < 0) {
          showFailureSnackbar(context, tr.totalSharesExceedTotal);
          return;
        }
      }

      final split = SplitExpenseModel(
        id: widget.split?.id,
        title: _titleController.text.trim(),
        totalAmount: totalAmount,
        paidByUser: paidByUser,
        discountMode:
            receipt?.split.discountMode ?? SplitExpenseModel.discountAmount,
        discountInput: receipt?.split.discountInput ?? 0,
        discountAmountPaise: receipt?.split.discountAmountPaise ?? 0,
        checkoutPayerContactId: receipt?.split.checkoutPayerContactId,
        checkoutPayerChosen: receipt?.split.checkoutPayerChosen ?? false,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        date: _selectedDate,
        status: widget.split?.status ?? AppConstants.statusPending,
        allocationMode: _isPerBill
            ? SplitExpenseModel.perBillAllocation
            : SplitExpenseModel.legacyAllocation,
        settlementMode:
            widget.split?.settlementMode ??
            SplitExpenseModel.edgeLedgerSettlement,
        settlementRouteMode:
            widget.split?.settlementMode ==
                SplitExpenseModel.reviewRequiredSettlement
            ? widget.split!.settlementRouteMode
            : _canUseSettlementRoute
            ? _settlementRouteMode
            : AppConstants.splitRouteOptimized,
        settlementMediatorContactId:
            widget.split?.settlementMode ==
                SplitExpenseModel.reviewRequiredSettlement
            ? widget.split!.settlementMediatorContactId
            : _canUseSettlementRoute &&
                  _settlementRouteMode == AppConstants.splitRouteMediator
            ? _settlementMediatorContactId
            : null,
      );

      final participants =
          receipt?.participants ??
          _participants.map((p) {
            final amountToSettle = (p.shareAmount - p.expensePaid).abs();
            final isSettled =
                amountToSettle <= 0 || p.paidAmount >= amountToSettle;
            return SplitParticipantModel(
              splitId: widget.split?.id ?? 0,
              contactId: p.contact.id!,
              shareAmount: p.shareAmount,
              expensePaid: p.expensePaid,
              paid: p.paidAmount,
              status: isSettled
                  ? AppConstants.statusPaid
                  : AppConstants.statusPending,
            );
          }).toList();

      final bills =
          receipt?.bills ??
          _bills
              .map((bill) => bill.toModel(widget.split?.id ?? 0, _selectedDate))
              .toList();

      final splitCubit = context.read<SplitCubit>();
      setState(() => _saving = true);
      int? savedSplitId;
      if (widget.split == null) {
        savedSplitId = await splitCubit.createSplit(split, participants, bills);
      } else {
        savedSplitId = await splitCubit.updateSplit(split, participants, bills);
      }

      if (!mounted) return;
      if (savedSplitId != null) {
        var receiptFailed = false;
        try {
          if (_receiptDraft != null) {
            await ReceiptAttachmentService.instance.saveForOwner(
              type: ReceiptAttachmentOwnerType.split,
              ownerId: savedSplitId,
              draft: _receiptDraft!,
            );
          } else if (_removeExistingReceipt) {
            await ReceiptAttachmentService.instance.removeForOwner(
              ReceiptAttachmentOwnerType.split,
              savedSplitId,
            );
          }
        } catch (_) {
          receiptFailed = true;
        }
        if (!mounted) return;
        setState(() => _saving = false);
        if (receiptFailed) {
          showFailureSnackbar(context, tr.receiptAttachmentFailed);
        }
        Navigator.pop(context, true);
      } else {
        setState(() => _saving = false);
        showFailureSnackbar(
          context,
          splitCubit.state.error ?? tr.saveGroupExpenseFailed,
        );
      }
    }
  }
}

class _SplitBillSheet extends StatefulWidget {
  final BillData? bill;
  final bool isEditing;
  final String splitTitle;
  final List<ParticipantData> participants;
  final DateTime selectedDate;
  final bool isPerBill;

  const _SplitBillSheet({
    required this.bill,
    required this.isEditing,
    required this.splitTitle,
    required this.participants,
    required this.selectedDate,
    required this.isPerBill,
  });

  @override
  State<_SplitBillSheet> createState() => _SplitBillSheetState();
}

class _SplitBillSheetState extends State<_SplitBillSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late bool _paidByUser;
  ContactModel? _paidByContact;
  bool _splitEqually = true;
  bool _everyoneSelection = true;
  final Set<int?> _selectedPeople = {};
  final Map<int?, TextEditingController> _shareControllers = {};
  String? _billError;

  @override
  void initState() {
    super.initState();
    final bill = widget.bill;
    _titleController = TextEditingController(
      text: bill?.title ?? widget.splitTitle,
    );
    _amountController = TextEditingController(
      text: bill == null ? '' : bill.amount.toStringAsFixed(2),
    );
    _paidByUser = bill?.paidByUser ?? true;
    _paidByContact = bill?.paidByContact;
    if (widget.isPerBill) {
      _splitEqually = bill?.splitEqually ?? true;
      _everyoneSelection = bill?.everyoneSelection ?? true;
      _selectedPeople.addAll(
        bill == null
            ? <int?>[null, ...widget.participants.map((p) => p.contact.id)]
            : bill.shares.map((share) => share.contactId),
      );
      if (_selectedPeople.length <= 1) _splitEqually = true;
      for (final id in _selectedPeople) {
        final paise = bill?.shares
            .where((share) => share.contactId == id)
            .map((share) => share.amountPaise)
            .firstOrNull;
        _shareControllers[id] = TextEditingController(
          text: paise == null
              ? ''
              : SplitBillAllocation.toRupees(paise).toStringAsFixed(2),
        );
      }
    }

    final participantIds = widget.participants
        .map((participant) => participant.contact.id)
        .whereType<int>()
        .toSet();
    if (!_paidByUser &&
        (_paidByContact?.id == null ||
            !participantIds.contains(_paidByContact!.id))) {
      _paidByUser = true;
      _paidByContact = null;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    for (final controller in _shareControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.receipt_long_rounded,
                  size: 20,
                  color: AppTheme.splitColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.isEditing ? tr.editBill : tr.addBill,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            CustomTextField(
              controller: _titleController,
              labelText: tr.billNameRequired,
              hintText: tr.billNameHint,
              prefixIcon: Icons.title_rounded,
              isDense: true,
              textCapitalization: TextCapitalization.words,
              validator: (value) {
                if (value == null || value.trim().isEmpty) return tr.required;
                return null;
              },
            ),
            const SizedBox(height: 10),
            AppAmountField(
              controller: _amountController,
              labelText: tr.billAmountRequired,
              hintText: '0.00',
              validator: (value) {
                if (value == null || value.trim().isEmpty) return tr.required;
                final amount = double.tryParse(value);
                if (amount == null) return tr.invalid;
                if (amount <= 0) return tr.mustBeGreaterThanZero;
                return null;
              },
              onChanged: (_) => setState(() => _billError = null),
            ),
            const SizedBox(height: 12),
            Text(
              tr.paidBy,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                _buildPayerChip(
                  label: tr.you,
                  selected: _paidByUser,
                  onTap: () {
                    setState(() {
                      _paidByUser = true;
                      _paidByContact = null;
                    });
                  },
                ),
                ...widget.participants.map((participant) {
                  final contact = participant.contact;
                  final selected =
                      !_paidByUser &&
                      _paidByContact?.id != null &&
                      _paidByContact?.id == contact.id;
                  return _buildPayerChip(
                    label: contact.name,
                    avatar: contact.avatar,
                    selected: selected,
                    onTap: () {
                      setState(() {
                        _paidByUser = false;
                        _paidByContact = contact;
                      });
                    },
                  );
                }),
              ],
            ),
            if (widget.isPerBill) ...[
              const SizedBox(height: 14),
              Text(
                tr.splitAmong,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  _buildPersonAvatar(null, tr.you, null),
                  for (final participant in widget.participants)
                    _buildPersonAvatar(
                      participant.contact.id,
                      participant.contact.name,
                      participant.contact.avatar,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _selectedPeople.isEmpty
                    ? tr.chooseBillSharer
                    : tr.sharingPeople(
                        _selectedPeople.map(_personName).join(', '),
                      ),
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr.splitEqually),
                value: _splitEqually,
                onChanged: _selectedPeople.length <= 1
                    ? null
                    : (value) {
                        setState(() {
                          if (!value) {
                            _fillManualFromEqual();
                            _everyoneSelection = false;
                          }
                          _splitEqually = value;
                          _billError = null;
                        });
                      },
              ),
              if (!_splitEqually) ...[
                for (final id in _selectedPeople)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 85,
                          child: Text(
                            _personName(id),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: AppAmountField(
                            controller: _shareControllers[id]!,
                            labelText: tr.personBillShare(_personName(id)),
                            onChanged: (_) => setState(() => _billError = null),
                          ),
                        ),
                      ],
                    ),
                  ),
              ] else if (_selectedPeople.isNotEmpty) ...[
                Text(
                  _equalPreview(),
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (_billError != null) ...[
                const SizedBox(height: 6),
                Text(_billError!, style: TextStyle(color: colorScheme.error)),
              ],
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(tr.cancel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      if (!_formKey.currentState!.validate()) return;
                      final amount = SplitBillAllocation.parsePaise(
                        _amountController.text,
                      );
                      if (amount == null || amount <= 0) return;
                      var shares = <SplitBillShareModel>[];
                      if (widget.isPerBill) {
                        if (_selectedPeople.isEmpty) {
                          setState(() => _billError = tr.chooseBillSharer);
                          return;
                        }
                        if (_splitEqually || _selectedPeople.length == 1) {
                          shares = SplitBillAllocation.equalShares(
                            amount,
                            _selectedPeople,
                          );
                        } else {
                          var total = 0;
                          for (final id in _selectedPeople) {
                            final paise = SplitBillAllocation.parsePaise(
                              _shareControllers[id]?.text ?? '',
                            );
                            if (paise == null) {
                              setState(() => _billError = tr.invalidBillShares);
                              return;
                            }
                            total += paise;
                            shares.add(
                              SplitBillShareModel(
                                contactId: id,
                                amountPaise: paise,
                              ),
                            );
                          }
                          if (total != amount) {
                            setState(() => _billError = tr.billSharesMustMatch);
                            return;
                          }
                        }
                      }
                      Navigator.pop(
                        context,
                        BillData(
                          id: widget.bill?.id,
                          title: _titleController.text.trim(),
                          amount: SplitBillAllocation.toRupees(amount),
                          paidByUser: _paidByUser,
                          paidByContact: _paidByContact,
                          date: widget.selectedDate,
                          note: widget.bill?.note,
                          splitEqually:
                              _splitEqually || _selectedPeople.length == 1,
                          everyoneSelection: _everyoneSelection,
                          shares: shares,
                        ),
                      );
                    },
                    child: Text(widget.isEditing ? tr.save : tr.add),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _personName(int? id) {
    if (id == null) return AppLocalizations.of(context)!.you;
    for (final participant in widget.participants) {
      if (participant.contact.id == id) return participant.contact.name;
    }
    return '?';
  }

  void _fillManualFromEqual() {
    final amount = SplitBillAllocation.parsePaise(_amountController.text) ?? 0;
    for (final share in SplitBillAllocation.equalShares(
      amount,
      _selectedPeople,
    )) {
      _shareControllers
          .putIfAbsent(share.contactId, () => TextEditingController())
          .text = SplitBillAllocation.toRupees(
        share.amountPaise,
      ).toStringAsFixed(2);
    }
  }

  String _equalPreview() {
    final amount = SplitBillAllocation.parsePaise(_amountController.text) ?? 0;
    return SplitBillAllocation.equalShares(amount, _selectedPeople)
        .map(
          (share) =>
              '${_personName(share.contactId)} ${CurrencyFormatter.format(SplitBillAllocation.toRupees(share.amountPaise))}',
        )
        .join(' • ');
  }

  Widget _buildPersonAvatar(int? id, String name, String? avatar) {
    final selected = _selectedPeople.contains(id);
    final color = Theme.of(context).colorScheme;
    return Tooltip(
      message: name,
      child: Semantics(
        button: true,
        selected: selected,
        label: name,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() {
              if (selected) {
                _selectedPeople.remove(id);
                _shareControllers.remove(id)?.dispose();
              } else {
                _selectedPeople.add(id);
                _shareControllers[id] = TextEditingController(text: '0.00');
              }
              _everyoneSelection = false;
              _billError = null;
              if (!_splitEqually && _selectedPeople.length <= 1) {
                _splitEqually = true;
              }
            });
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: selected
                        ? AppTheme.splitColor
                        : color.outlineVariant,
                    width: 2,
                  ),
                ),
                child: AppListAvatar(
                  label: name,
                  avatar: avatar,
                  fallbackText: id == null
                      ? 'ME'
                      : _AddSplitScreenState._initials(name),
                  size: 42,
                ),
              ),
              if (selected)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: CircleAvatar(
                    radius: 8,
                    backgroundColor: AppTheme.splitColor,
                    child: const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 11,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPayerChip({
    required String label,
    String? avatar,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return ActionChip(
      avatar: avatar != null && avatar.trim().isNotEmpty
          ? AppListAvatar(label: label, avatar: avatar, size: 24)
          : Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.person_outline_rounded,
              size: 16,
              color: selected ? Colors.white : AppTheme.splitColor,
            ),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: onTap,
      backgroundColor: colorScheme.surfaceContainerHighest.withValues(
        alpha: 0.45,
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : colorScheme.onSurface,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide(
        color: selected
            ? AppTheme.splitColor
            : colorScheme.outlineVariant.withValues(alpha: 0.7),
      ),
      color: WidgetStateProperty.resolveWith<Color?>(
        (states) => selected ? AppTheme.splitColor : null,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}

// Helper class to manage participant data
class ParticipantData {
  final ContactModel contact;
  double shareAmount;
  double expensePaid;
  double paidAmount;

  ParticipantData({
    required this.contact,
    required this.shareAmount,
    this.expensePaid = 0,
    this.paidAmount = 0,
  });
}

class BillData {
  final int? id;
  String title;
  String kind;
  double amount;
  bool paidByUser;
  ContactModel? paidByContact;
  DateTime date;
  String? note;
  bool splitEqually;
  bool everyoneSelection;
  List<SplitBillShareModel> shares;

  BillData({
    this.id,
    required this.title,
    this.kind = SplitBillModel.itemKind,
    required this.amount,
    required this.paidByUser,
    this.paidByContact,
    required this.date,
    this.note,
    this.splitEqually = true,
    this.everyoneSelection = true,
    this.shares = const [],
  });

  SplitBillModel toModel(int splitId, DateTime date) => SplitBillModel(
    id: id,
    splitId: splitId,
    title: title,
    kind: kind,
    amount: amount,
    paidByUser: paidByUser,
    paidByContactId: paidByUser ? null : paidByContact?.id,
    date: date,
    note: note,
    splitEqually: splitEqually,
    everyoneSelection: everyoneSelection,
    shares: shares,
  );
}

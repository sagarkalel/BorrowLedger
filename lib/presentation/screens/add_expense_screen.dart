import 'package:borrow_ledger/core/constants/app_functions.dart';
import 'package:borrow_ledger/core/utils/currency_formatter.dart';
import 'package:borrow_ledger/data/models/expense_model.dart';
import 'package:borrow_ledger/core/services/receipt_attachment_service.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../cubit/expense_cubit.dart';
import '../widgets/app_amount_field.dart';
import '../widgets/app_date_field.dart';
import '../widgets/app_dropdown_field.dart';
import '../widgets/app_list_avatar.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/receipt_attachment_editor.dart';

class AddExpenseScreen extends StatefulWidget {
  final ExpenseModel? expense; // For editing

  const AddExpenseScreen({super.key, this.expense});

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  String? _selectedCategory;
  ReceiptAttachmentModel? _existingReceipt;
  ReceiptAttachmentDraft? _receiptDraft;
  bool _removeExistingReceipt = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    // If editing, populate fields
    if (widget.expense != null) {
      _amountController.text = widget.expense!.amount.toString();
      _descriptionController.text = widget.expense!.description ?? '';
      _selectedDate = widget.expense!.date;
      _selectedCategory = widget.expense!.category;
      _loadExistingReceipt();
    }
  }

  Future<void> _loadExistingReceipt() async {
    final id = widget.expense?.id;
    if (id == null) return;
    final attachment = await ReceiptAttachmentService.instance.getForExpense(
      id,
    );
    if (mounted) setState(() => _existingReceipt = attachment);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.expense != null;
    final colorScheme = Theme.of(context).colorScheme;
    final tr = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(isEditing ? tr.editExpense : tr.addExpense)),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: FilledButton(
          onPressed: _saving ? null : _saveExpense,
          child: Text(isEditing ? tr.updateExpense : tr.saveExpense),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Expense indicator
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      AppListAvatar(
                        label: tr.personalExpense,
                        centerIcon: Icons.receipt_long_rounded,
                        indicatorIcon: Icons.currency_rupee,
                        indicatorColor: colorScheme.secondary,
                        size: 38,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr.personalExpense,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr.trackYourSpending,
                              style: TextStyle(
                                fontSize: 12,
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
              ),
              const SizedBox(height: 9),

              _buildComposerSection(
                context,
                icon: Icons.receipt_long_outlined,
                title: 'Details',
                child: Column(
                  children: [
                    AppAmountField(
                      controller: _amountController,
                      labelText: tr.amount,
                      hintText: '0.00',
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return tr.pleaseEnterAmount;
                        }
                        if (double.tryParse(value) == null) {
                          return tr.pleaseEnterValidAmount;
                        }
                        if (double.parse(value) <= 0) {
                          return tr.amountMustBeGreaterThanZero;
                        }
                        return null;
                      },
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    AppDropdownField<String>(
                      value: _selectedCategory,
                      labelText: tr.category,
                      prefixIcon: Icons.category_rounded,
                      isDense: true,
                      items: AppConstants.expenseCategories
                          .map(
                            (category) => AppDropdownItem(
                              value: category,
                              label: getCategoryLabel(context, category),
                              icon: getCategoryIcon(category),
                              color: getCategoryColor(category),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedCategory = value;
                        });
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return tr.pleaseSelectCategory;
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 9),

              _buildExpensePreview(context, tr),
              const SizedBox(height: 9),

              _buildComposerSection(
                context,
                icon: Icons.calendar_today_outlined,
                title: 'When',
                child: AppDateField(
                  labelText: tr.date,
                  valueText: DateFormat(
                    AppConstants.dateFormat,
                  ).format(_selectedDate),
                  onTap: () => _selectDate(context),
                ),
              ),
              const SizedBox(height: 9),

              _buildComposerSection(
                context,
                icon: Icons.notes_outlined,
                title: 'Note',
                child: CustomTextField(
                  controller: _descriptionController,
                  labelText: tr.descriptionOptional,
                  prefixIcon: Icons.notes_rounded,
                  hintText: tr.whatDidYouSpendOn,
                  isDense: true,
                  maxLines: 4,
                  maxLength: 200,
                ),
              ),
              const SizedBox(height: 10),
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
              const SizedBox(height: 10),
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
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        child,
      ],
    );
  }

  Widget _buildExpensePreview(BuildContext context, AppLocalizations tr) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final amount = double.tryParse(_amountController.text.trim());
    final category = _selectedCategory == null
        ? tr.category
        : getCategoryLabel(context, _selectedCategory!);
    final accentColor = _selectedCategory == null
        ? colorScheme.secondary
        : getCategoryColor(_selectedCategory!);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          Icon(Icons.payments_outlined, size: 18, color: accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Expense ${_formatAmount(amount)} • $category',
              style: TextStyle(
                fontSize: 13.2,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  String _formatAmount(double? amount) {
    if (amount == null || amount.isNaN) return CurrencyFormatter.format(0);
    return CurrencyFormatter.format(amount.clamp(0, double.infinity));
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

  Future<void> _saveExpense() async {
    if (_formKey.currentState!.validate() && !_saving) {
      setState(() => _saving = true);
      final expense = ExpenseModel(
        id: widget.expense?.id,
        amount: double.parse(_amountController.text),
        category: _selectedCategory!,
        description: _descriptionController.text.isEmpty
            ? null
            : _descriptionController.text,
        date: _selectedDate,
      );

      final cubit = context.read<ExpenseCubit>();
      final id = widget.expense == null
          ? await cubit.createExpense(expense)
          : await cubit.updateExpense(expense);
      if (!mounted) return;
      if (id == null) {
        setState(() => _saving = false);
        showFailureSnackbar(
          context,
          cubit.state.error ?? 'Could not save expense.',
        );
        return;
      }

      var receiptFailed = false;
      try {
        if (_receiptDraft != null) {
          await ReceiptAttachmentService.instance.saveForOwner(
            type: ReceiptAttachmentOwnerType.expense,
            ownerId: id,
            draft: _receiptDraft!,
          );
        } else if (_removeExistingReceipt) {
          await ReceiptAttachmentService.instance.removeForOwner(
            ReceiptAttachmentOwnerType.expense,
            id,
          );
        }
      } catch (_) {
        receiptFailed = true;
      }
      if (!mounted) return;
      if (receiptFailed) {
        showFailureSnackbar(
          context,
          AppLocalizations.of(context)!.receiptAttachmentFailed,
        );
      }
      Navigator.pop(context);
    }
  }
}

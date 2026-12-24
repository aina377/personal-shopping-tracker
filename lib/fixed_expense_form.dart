import 'dart:async';

import 'package:flutter/material.dart';

import 'models/app_category.dart';
import 'models/category_catalogue.dart';
import 'models/expense.dart';
import 'models/fixed_expense.dart';
import 'services/budget_alert_service.dart';
import 'services/budget_summary.dart' show formatRinggit;
import 'models/category_memory.dart';
import 'services/category_memory_loader.dart';
import 'services/category_service.dart';
import 'services/duplicate_guard.dart';
import 'services/expense_service.dart';
import 'services/fixed_expense_service.dart';
import 'utils/expense_format.dart' show formatExpenseDate;
import 'widgets/budget_minimum_ui.dart';
import 'widgets/category_badge.dart';
import 'widgets/duplicate_dialogs.dart';
import 'widgets/ui/ui.dart';

/// The two kinds of record the Add Expense screen can create.
enum ExpenseKind {
  additional,
  fixed;

  String get label => switch (this) {
    ExpenseKind.additional => 'Additional',
    ExpenseKind.fixed => 'Fixed',
  };
}

/// Adds or edits a fixed expense: a commitment paid every week or month for a
/// fixed amount between a start and an end date, such as rent, a phone bill or
/// an instalment. The app then records each payment by itself.
class FixedExpenseForm extends StatefulWidget {
  const FixedExpenseForm({
    required this.studentId,
    this.existing,
    this.onKindChanged,
    this.clock = DateTime.now,
    this.categoryLoader,
    super.key,
  });

  final String studentId;

  /// The fixed expense being edited, or null for a new one.
  final FixedExpense? existing;

  /// Shows the Additional / Fixed switch above the form when given. Only the
  /// form for a new expense has it; an existing record keeps its kind.
  final ValueChanged<ExpenseKind>? onKindChanged;

  final DateTime Function() clock;

  /// Loads the category catalogue. Injected only by tests.
  final Future<List<Category>> Function()? categoryLoader;

  @override
  State<FixedExpenseForm> createState() => _FixedExpenseFormState();
}

class _FixedExpenseFormState extends State<FixedExpenseForm> {
  CategoryCatalogue _catalogue = CategoryCatalogue(const <Category>[]);
  bool _categoriesLoading = true;

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  late final _service = FixedExpenseService();
  late final _budgetAlertService = BudgetAlertService();

  String? _selectedCategory;
  bool _categoryChosenManually = false;
  bool _categorySuggested = false;

  FixedFrequency _frequency = FixedFrequency.monthly;
  DateTime? _startDate;
  DateTime? _endDate;

  /// A commitment with no end date: for life, or the student cannot say when
  /// it ends.
  bool _noEnd = false;

  /// Shown under the end date after a failed save attempt, because a date
  /// field is not a text field with a validator of its own.
  bool _showDateErrors = false;
  bool _isSaving = false;

  bool get _isNew => widget.existing == null;

  /// Once payments are recorded the start date no longer moves, otherwise
  /// the payments already recorded would no longer line up with the schedule.
  bool get _startLocked => widget.existing?.recordedThrough != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    unawaited(_loadCategories());
    if (existing == null) unawaited(_learnFromHistory());

    _nameController.addListener(_onNameChanged);
    _amountController.addListener(_refresh);

    if (existing == null) return;
    _categoryChosenManually = true;
    _nameController.text = existing.name;
    _amountController.text = existing.amount.toStringAsFixed(2);
    _frequency = existing.frequency;
    _startDate = existing.startDate;
    _endDate = existing.endDate;
    _noEnd = existing.endDate == null;
  }

  @override
  void dispose() {
    _nameController.removeListener(_onNameChanged);
    _amountController.removeListener(_refresh);
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _loadCategories() async {
    CategoryCatalogue catalogue;
    try {
      final loader = widget.categoryLoader ?? CategoryService().fetchCategories;
      catalogue = CategoryCatalogue.fromStored(await loader());
    } catch (_) {
      catalogue = CategoryCatalogue.defaults;
    }
    if (!mounted) return;

    setState(() {
      _catalogue = catalogue;
      _categoriesLoading = false;

      final existing = widget.existing;
      if (existing != null) {
        _selectedCategory = catalogue
            .find(
              categoryId: existing.categoryId,
              categoryName: existing.categoryName,
            )
            ?.categoryId;
      } else if (!catalogue.contains(_selectedCategory)) {
        _selectedCategory = null;
        _categorySuggested = false;
      }
    });
  }

  CategoryMemory _memory = CategoryMemory.empty;

  Future<void> _learnFromHistory() async {
    final memory = await loadCategoryMemory(widget.studentId);
    if (!mounted) return;
    _memory = memory;
    _onNameChanged();
  }

  void _onNameChanged() {
    if (_categoryChosenManually) {
      _refresh();
      return;
    }
    final suggestion = _catalogue.suggest(
      _nameController.text,
      memory: _memory,
    );
    setState(() {
      _selectedCategory = suggestion;
      _categorySuggested = suggestion != null;
    });
  }

  double? get _amount {
    final amount = double.tryParse(_amountController.text.trim());
    return amount != null && amount.isFinite && amount > 0 ? amount : null;
  }

  /// How many payments the schedule holds, for the preview.
  int get _paymentCount {
    final start = _startDate;
    final end = _endDate;
    if (_noEnd || start == null || end == null || end.isBefore(start)) return 0;

    final preview = FixedExpense(
      id: '',
      studentId: widget.studentId,
      name: '',
      categoryId: '',
      categoryName: '',
      amount: 0,
      frequency: _frequency,
      startDate: start,
      endDate: end,
      createdAt: start,
      updatedAt: start,
    );
    return preview.dueCountBetween(start, end);
  }

  DateTime get _today {
    final now = widget.clock();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickStart() async {
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? today,
      firstDate: DateTime(today.year - 1, today.month, today.day),
      lastDate: DateTime(today.year + 10, 12, 31),
      helpText: 'First payment date',
    );
    if (picked == null) return;
    setState(() => _startDate = picked);
  }

  Future<void> _pickEnd() async {
    final today = _today;
    final start = _startDate ?? today;
    final initial = _endDate != null && !_endDate!.isBefore(start)
        ? _endDate!
        : start;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start,
      lastDate: DateTime(start.year + 30, 12, 31),
      helpText: 'Last payment date',
    );
    if (picked == null) return;
    setState(() => _endDate = picked);
  }

  String? get _startError {
    if (!_showDateErrors) return null;
    return _startDate == null ? 'Please choose the start date' : null;
  }

  String? get _endError {
    if (!_showDateErrors || _noEnd) return null;
    final end = _endDate;
    if (end == null) return 'Please choose the end date';
    final start = _startDate;
    if (start != null && end.isBefore(start)) {
      return 'The end date cannot be before the start date';
    }
    return null;
  }

  /// A fixed expense with the same name and overlapping dates would record the
  /// same bill twice. Asks the student, who can go back, drop the new one or
  /// keep both. Returns true when saving should go on.
  Future<bool> _resolveFixedDuplicate({
    required String name,
    required double amount,
    required DateTime start,
    required DateTime? end,
    String? ignoreId,
  }) async {
    final FixedExpense? match;
    try {
      final others = await _service.fetchStudentFixedExpenses(widget.studentId);
      match = DuplicateGuard.sameFixedCommitment(
        name: name,
        startDate: start,
        endDate: end,
        fixedExpenses: others,
        ignoreId: ignoreId,
      );
    } catch (_) {
      // Without the list nothing can be compared; saving must still work.
      return true;
    }
    if (match == null || !mounted) return true;

    final editing = ignoreId != null;
    final drop = await showSameFixedDialog(
      context,
      match,
      amount: amount,
      editing: editing,
    );
    if (drop == null || !mounted) return false;
    if (drop) {
      if (editing) {
        // The form stays open so the dates or the name can be corrected.
        showAppMessage(context, 'Change not saved.');
        return false;
      }
      showAppMessage(context, 'Not added.');
      Navigator.pop(context);
      return false;
    }
    return true;
  }

  /// A new fixed expense records its payments by itself, so an Additional
  /// expense that already covers one of them would be counted twice. The
  /// student chooses: turn it into the fixed expense, keep both, or go back.
  /// Returns true when saving should go on.
  Future<bool> _resolveAdditionalDuplicate({
    required Category category,
    required double amount,
    required DateTime start,
    required DateTime? end,
  }) async {
    final Expense? match;
    final ExpenseService expenseService;
    try {
      expenseService = ExpenseService();
      final expenses = await expenseService.fetchStudentExpenses(
        widget.studentId,
      );
      match = DuplicateGuard.expenseMatchForFixed(
        categoryId: category.categoryId,
        categoryName: category.categoryName,
        amount: amount,
        frequency: _frequency,
        startDate: start,
        endDate: end,
        today: _today,
        expenses: expenses,
      );
    } catch (_) {
      // Without the list nothing can be compared; saving must still work.
      return true;
    }
    if (match == null || !mounted) return true;

    final replace = await showAlreadyRecordedDialog(context, match);
    if (replace == null) return false;
    if (replace) await expenseService.deleteExpense(match);
    return true;
  }

  /// Deleting from the edit form, for a student who meets a duplicate while
  /// editing and would rather remove this commitment than change it.
  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null || _isSaving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_outline_rounded,
        danger: true,
        title: 'Delete fixed expense?',
        message:
            'No more payments of "${existing.name}" will be recorded. The '
            'payments already recorded stay in your expenses.',
        confirmLabel: 'Delete',
        onConfirm: () => Navigator.pop(context, true),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await _service.deleteFixedExpense(existing);
      if (!mounted) return;
      showAppMessage(context, 'Fixed expense deleted.');
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      showAppMessage(
        context,
        'Unable to delete the fixed expense.\n$error',
        isError: true,
      );
    }
  }

  Future<void> _save() async {
    setState(() => _showDateErrors = true);
    final formValid = _formKey.currentState!.validate();
    if (!formValid || _startError != null || _endError != null) return;

    setState(() => _isSaving = true);

    final category =
        _catalogue.find(categoryId: _selectedCategory) ?? Category.unknown;
    final name = _nameController.text.trim();
    final amount = double.parse(_amountController.text.trim());
    final start = _startDate!;
    final end = _noEnd ? null : _endDate!;
    final existing = widget.existing;

    try {
      if (existing == null) {
        final sameBill = await _resolveFixedDuplicate(
          name: name,
          amount: amount,
          start: start,
          end: end,
        );
        if (!sameBill) {
          if (mounted) setState(() => _isSaving = false);
          return;
        }
        final proceed = await _resolveAdditionalDuplicate(
          category: category,
          amount: amount,
          start: start,
          end: end,
        );
        if (!proceed) {
          if (mounted) setState(() => _isSaving = false);
          return;
        }
        await _service.createFixedExpense(
          studentId: widget.studentId,
          category: category,
          name: name,
          amount: amount,
          frequency: _frequency,
          startDate: start,
          endDate: end,
        );
      } else {
        // Only a new name or new dates can make it overlap another one.
        final overlapCanChange =
            name != existing.name ||
            start != existing.startDate ||
            end != existing.endDate;
        if (overlapCanChange) {
          final fine = await _resolveFixedDuplicate(
            name: name,
            amount: amount,
            start: start,
            end: end,
            ignoreId: existing.id,
          );
          if (!fine) {
            if (mounted) setState(() => _isSaving = false);
            return;
          }
        }
        await _service.updateFixedExpense(
          existing: existing,
          category: category,
          name: name,
          amount: amount,
          frequency: _frequency,
          startDate: start,
          endDate: end,
        );
      }

      // Payments already due (a start date in the past, or today) are
      // recorded now, so the expenses and the budget are right at once.
      try {
        await _service.recordDue(widget.studentId, today: _today);
        await _budgetAlertService.evaluate(studentId: widget.studentId);
      } catch (_) {
        // The fixed expense is saved. The app records the payments again the
        // next time it opens, so this is not a failed save.
      }

      if (!mounted) return;
      // A commitment is real whether or not the budget covers it, so the
      // budget is only checked after the fixed expense is kept.
      await offerBudgetRaiseIfNeeded(context, studentId: widget.studentId);

      if (!mounted) return;
      Navigator.pop(context, <String, dynamic>{
        'fixed': true,
        'itemName': name,
        'price': amount,
      });
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        'Unable to save the fixed expense. Please try again.\n$error',
        isError: true,
      );
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onKindChanged = widget.onKindChanged;
    final category = _catalogue.find(categoryId: _selectedCategory);

    return AuroraScrollPage(
      title: _isNew ? 'Add Expense' : 'Edit Fixed Expense',
      overline: _isNew ? 'New record' : 'Update commitment',
      animate: false,
      bodyPadding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onKindChanged != null) ...[
            SlidingSegmented<ExpenseKind>(
              values: ExpenseKind.values,
              selected: ExpenseKind.fixed,
              onDark: true,
              enabled: !_isSaving,
              labelOf: (kind) => kind.label,
              onChanged: onKindChanged,
            ),
            const SizedBox(height: 14),
          ],
          _FixedPreview(
            name: _nameController.text.trim(),
            categoryName: category?.categoryName,
            categoryIcon: category?.iconData,
            amount: _amount,
            frequency: _frequency,
            payments: _paymentCount,
            openEnded: _noEnd,
          ),
        ],
      ),
      bottomBar: FrostedActionBar(
        child: GradientButton(
          label: _isSaving
              ? 'Saving...'
              : _isNew
              ? 'Save Expense'
              : 'Save Changes',
          icon: Icons.check_circle_rounded,
          busy: _isSaving,
          onPressed: _save,
        ),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const GroupLabel('Commitment details'),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _FieldLabel('Name'),
                      TextFormField(
                        controller: _nameController,
                        enabled: !_isSaving,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'e.g. Rent, Phone bill, SPayLater',
                          prefixIcon: const Icon(Icons.shopping_bag_outlined),
                          fillColor: AppColors.surfaceAlt,
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Please enter the name'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      const _FieldLabel('Amount (RM)'),
                      TextFormField(
                        controller: _amountController,
                        enabled: !_isSaving,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          hintText: 'e.g. 133.33',
                          prefixIcon: const Icon(Icons.payments_outlined),
                          prefixText: 'RM ',
                          fillColor: AppColors.surfaceAlt,
                          errorMaxLines: 2,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter the amount';
                          }
                          final amount = double.tryParse(value.trim());
                          if (amount == null ||
                              !amount.isFinite ||
                              amount <= 0) {
                            return 'Enter a valid amount greater than RM 0';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 18),
                      const _FieldLabel('Category'),
                      _categoryField(),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const GroupLabel('Schedule'),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SlidingSegmented<FixedFrequency>(
                        values: FixedFrequency.values,
                        selected: _frequency,
                        enabled: !_isSaving,
                        labelOf: (frequency) => frequency.label,
                        iconOf: (frequency) =>
                            frequency == FixedFrequency.weekly
                            ? Icons.view_week_rounded
                            : Icons.calendar_month_rounded,
                        onChanged: (frequency) =>
                            setState(() => _frequency = frequency),
                      ),
                      const SizedBox(height: 18),
                      const _FieldLabel('Start date'),
                      _DateField(
                        value: _startDate,
                        placeholder: 'Select a date',
                        icon: Icons.event_rounded,
                        errorText: _startError,
                        onTap: _isSaving || _startLocked ? null : _pickStart,
                      ),
                      if (_startLocked)
                        const _FieldNote(
                          'The start date cannot change once payments have '
                          'been recorded.',
                        ),
                      const SizedBox(height: 18),
                      const _FieldLabel('End date'),
                      if (!_noEnd)
                        _DateField(
                          value: _endDate,
                          placeholder: 'Select a date',
                          icon: Icons.event_busy_rounded,
                          errorText: _endError,
                          onTap: _isSaving ? null : _pickEnd,
                        ),
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        title: const Text('No end date'),
                        subtitle: const Text(
                          'For a commitment that goes on for life, or when '
                          'you are not sure when it ends.',
                        ),
                        value: _noEnd,
                        onChanged: _isSaving
                            ? null
                            : (value) => setState(() => _noEnd = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                InfoBanner(
                  icon: Icons.auto_awesome_rounded,
                  message: _isNew
                      ? 'Each payment is recorded for you on its due date, '
                            'from the start date until the end date, or until '
                            'you stop it when there is none. A start '
                            'date in the past records the payments that '
                            'have already fallen due.'
                      : 'Changes apply to the payments from now on. '
                            'Payments already recorded keep their amount.',
                ),
                if (!_isNew) ...[
                  const SizedBox(height: 14),
                  TextButton.icon(
                    onPressed: _isSaving ? null : _delete,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Delete this fixed expense'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.dangerText,
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _categoryField() {
    return DropdownButtonFormField<String>(
      key: ValueKey<String?>('${_selectedCategory ?? ''}|$_categoriesLoading'),
      initialValue: _selectedCategory,
      isExpanded: true,
      borderRadius: BorderRadius.circular(AppRadii.md),
      dropdownColor: AppColors.surface,
      icon: const Icon(Icons.expand_more_rounded),
      hint: Text(
        _categoriesLoading ? 'Loading categories...' : 'Select a category',
      ),
      validator: (value) => value == null ? 'Please select a category' : null,
      decoration: InputDecoration(
        helperText: _categorySuggested ? 'Suggested from the name' : null,
        helperStyle: TextStyle(
          color: AppColors.primaryDeep,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        prefixIcon: Icon(
          _categorySuggested
              ? Icons.auto_awesome_rounded
              : Icons.category_outlined,
          color: _categorySuggested ? AppColors.primary : null,
        ),
        fillColor: _categorySuggested
            ? AppColors.primaryTint
            : AppColors.surfaceAlt,
      ),
      items: _catalogue.categories.map((category) {
        return DropdownMenuItem<String>(
          value: category.categoryId,
          child: Row(
            children: [
              CategoryBadge(iconName: category.icon, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  category.categoryName,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: _categoriesLoading || _isSaving
          ? null
          : (value) {
              if (value == null) return;
              setState(() {
                _selectedCategory = value;
                _categoryChosenManually = true;
                _categorySuggested = false;
              });
            },
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
          color: AppColors.inkSoft,
        ),
      ),
    );
  }
}

class _FieldNote extends StatelessWidget {
  const _FieldNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.muted,
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// A tappable date field that looks like the text fields around it.
class _DateField extends StatelessWidget {
  const _DateField({
    required this.value,
    required this.placeholder,
    required this.icon,
    required this.onTap,
    this.errorText,
  });

  final DateTime? value;
  final String placeholder;
  final IconData icon;
  final String? errorText;

  /// Null disables the field.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final date = value;
    final radius = BorderRadius.circular(AppRadii.md);

    return Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: InputDecorator(
          decoration: InputDecoration(
            prefixIcon: Icon(icon),
            fillColor: AppColors.surfaceAlt,
            errorText: errorText,
            enabled: onTap != null,
          ),
          child: Text(
            date == null ? placeholder : formatExpenseDate(date),
            style: TextStyle(
              fontSize: 16,
              color: date == null ? AppColors.muted : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// A glass summary on the aurora that fills in as the student types: what is
/// paid, how often and how much it comes to in all.
class _FixedPreview extends StatelessWidget {
  const _FixedPreview({
    required this.name,
    required this.categoryName,
    required this.categoryIcon,
    required this.amount,
    required this.frequency,
    required this.payments,
    required this.openEnded,
  });

  final String name;
  final String? categoryName;
  final IconData? categoryIcon;
  final double? amount;
  final FixedFrequency frequency;
  final int payments;
  final bool openEnded;

  @override
  Widget build(BuildContext context) {
    final amount = this.amount;
    final perPayment = amount ?? 0;
    final unit = frequency == FixedFrequency.weekly ? 'week' : 'month';
    final detail = openEnded
        ? (amount == null
              ? 'No end date'
              : '${formatRinggit(amount)} a $unit  ·  no end date')
        : amount != null && payments > 0
        ? '$payments ${payments == 1 ? 'payment' : 'payments'}  ·  '
              '${formatRinggit(perPayment * payments)} in all'
        : 'Choose the start and end date';

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.spark, Color(0xFF6366F1)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              categoryIcon ?? Icons.event_repeat_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (categoryName ?? 'No category yet').toUpperCase(),
                  style: TextStyle(
                    color: categoryName == null
                        ? Colors.white.withValues(alpha: 0.5)
                        : AppColors.spark,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name.isEmpty ? 'Your commitment' : name,
                  style: TextStyle(
                    color: Colors.white.withValues(
                      alpha: name.isEmpty ? 0.45 : 1,
                    ),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatRinggit(perPayment),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              Text(
                'every $unit',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.68),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

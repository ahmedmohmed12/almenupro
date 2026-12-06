import 'package:flutter/material.dart';

import '../../models/expense.dart';
import '../../services/admin_auth_service.dart';
import '../../services/api_service.dart';
import '../../services/expense_ledger_service.dart';
import '../../services/inventory_api_service.dart';
import '../../services/super_admin_scope_service.dart';
import '../../theme/app_theme.dart';
import 'inventory/inventory_purchase_invoice_sheet.dart';
import 'inventory/inventory_theme.dart';
import 'admin_breakpoints.dart';
import 'admin_cashier_expense_approvals_tab.dart';
import 'admin_wamd_approvals_tab.dart';
import 'admin_profit_loss_card.dart';
import 'admin_responsive_layout.dart';

class AdminExpensesPanel extends StatefulWidget {
  const AdminExpensesPanel({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  State<AdminExpensesPanel> createState() => _AdminExpensesPanelState();
}

class _AdminExpensesPanelState extends State<AdminExpensesPanel> {
  var _loading = true;
  String? _error;
  String? _category;
  List<ExpenseRecord> _expenses = const [];

  String get _restaurantId {
    if (AdminAuthService.instance.isRestaurantAdmin) {
      return AdminAuthService.instance.restaurantId ??
          ApiService.defaultRestaurantId;
    }
    return SuperAdminScopeService.instance.effectiveRestaurantId;
  }

  @override
  void initState() {
    super.initState();
    SuperAdminScopeService.instance.addListener(_onScopeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    SuperAdminScopeService.instance.removeListener(_onScopeChanged);
    super.dispose();
  }

  void _onScopeChanged() => _load();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final expenses = await ApiService.instance.fetchExpenses(
        restaurantId: _restaurantId,
        category: _category,
      );
      if (!mounted) return;
      setState(() {
        _expenses = expenses;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _confirmDelete(ExpenseRecord expense) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المصروف'),
        content: Text('حذف "${expense.title}"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.instance.deleteExpense(
        expense.id,
        restaurantId: _restaurantId,
      );
      if (!mounted) return;
      setState(() {
        _expenses = _expenses.where((row) => row.id != expense.id).toList();
      });
      ExpenseLedgerService.instance.notifyChanged();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openSupplierPurchaseInvoice() async {
    try {
      final items = await InventoryApiService.instance.fetchItems(restaurantId: _restaurantId);
      final raw = items
          .where((row) => (row['itemType']?.toString() ?? 'RAW') == 'RAW')
          .where((row) => row['isActive'] != false)
          .toList();
      if (raw.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد مواد خام لإضافتها للفاتورة')),
        );
        return;
      }
      final suppliers =
          await InventoryApiService.instance.fetchSuppliers(restaurantId: _restaurantId);
      if (!mounted) return;
      final ok = await showInventoryPurchaseInvoiceSheet(
        context: context,
        restaurantId: _restaurantId,
        stockItems: raw,
        suppliers: suppliers,
        reloadSuppliers: () =>
            InventoryApiService.instance.fetchSuppliers(restaurantId: _restaurantId),
        onSuccess: () async {
          ExpenseLedgerService.instance.notifyChanged();
          await _load();
        },
        saveMode: InventoryPurchaseSaveMode.draftAndApprove,
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم اعتماد فاتورة المورد (مخزون + حركة يومية) دون تكرار في قائمة المصاريف',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openEditor() async {
    final created = await showModalBottomSheet<ExpenseRecord>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ExpenseEditorSheet(
        onOpenSupplierInvoice: _openSupplierPurchaseInvoice,
      ),
    );
    if (created == null) return;
    try {
      final saved = await ApiService.instance.createExpense(
        created,
        restaurantId: _restaurantId,
      );
      if (!mounted) return;
      final matchesFilter =
          _category == null || _category == saved.category;
      setState(() {
        if (matchesFilter) {
          _expenses = [saved, ..._expenses];
        }
      });
      ExpenseLedgerService.instance.notifyChanged();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final needsSelection = AdminAuthService.instance.isSuperAdmin &&
        !SuperAdminScopeService.instance.hasEffectiveRestaurant;

    final tabIndex = widget.initialTabIndex.clamp(0, 2);
    return DefaultTabController(
      length: 3,
      initialIndex: tabIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminResponsivePage(
            scrollable: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminSectionHeader(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'إدارة المصاريف',
                  subtitle: 'سجّل المصروفات واطّلع على صافي الربح والخسارة تلقائياً',
                  actions: [
                    FilledButton.icon(
                      onPressed: needsSelection ? null : _openEditor,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة مصروف'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(200, 48),
                        backgroundColor: const Color(0xFF6B1124),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'الحركة اليومية والمصاريف'),
                    Tab(text: 'اعتماد درج الكاشير'),
                    Tab(text: 'مراجعة ومض'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                SingleChildScrollView(
                  primary: false,
                  child: AdminResponsivePage(
                    scrollable: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (needsSelection)
                          const Text(
                            'اختر مطعماً من الشريط الجانبي لعرض المصاريف والتقارير المالية.',
                            style: TextStyle(color: Colors.orange),
                          )
                        else ...[
                          const AdminProfitLossCard(),
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilterChip(
                                label: const Text('الكل'),
                                selected: _category == null,
                                onSelected: (_) {
                                  setState(() => _category = null);
                                  _load();
                                },
                              ),
                              ...expenseCategoryKeys.map(
                                (key) => FilterChip(
                                  label: Text(expenseCategoryLabel(key)),
                                  selected: _category == key,
                                  onSelected: (_) {
                                    setState(() => _category = key);
                                    _load();
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_loading)
                            const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(
                                child: CircularProgressIndicator(color: AppTheme.brandOrange),
                              ),
                            )
                          else if (_error != null)
                            Text(_error!, style: const TextStyle(color: Colors.red))
                          else if (_expenses.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Text('لا توجد مصاريف في هذا التصنيف بعد.'),
                            )
                          else
                            ..._expenses.map((expense) => _ExpenseTile(
                                  expense: expense,
                                  compact: AdminBreakpoints.isCompact(context),
                                  onDelete: () => _confirmDelete(expense),
                                )),
                        ],
                      ],
                    ),
                  ),
                ),
                needsSelection
                    ? const Center(child: Text('اختر مطعماً أولاً'))
                    : const AdminCashierExpenseApprovalsTab(),
                needsSelection
                    ? const Center(child: Text('اختر مطعماً أولاً'))
                    : const SingleChildScrollView(
                        padding: EdgeInsets.all(16),
                        child: AdminWamdApprovalsTab(),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseEditorSheet extends StatefulWidget {
  const _ExpenseEditorSheet({required this.onOpenSupplierInvoice});

  final Future<void> Function() onOpenSupplierInvoice;

  @override
  State<_ExpenseEditorSheet> createState() => _ExpenseEditorSheetState();
}

class _ExpenseEditorSheetState extends State<_ExpenseEditorSheet> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String _category = 'other';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (_title.text.trim().isEmpty || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل العنوان ومبلغاً أكبر من صفر')),
      );
      return;
    }
    final iso = _date.toIso8601String().sliceDate();
    Navigator.pop(
      context,
      ExpenseRecord(
        id: '',
        title: _title.text.trim(),
        category: _category,
        amount: amount,
        date: iso,
        notes: _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: _category == 'suppliers' ? 0.35 : 0.72,
        maxChildSize: 0.92,
        builder: (_, scroll) => SingleChildScrollView(
          controller: scroll,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('إضافة مصروف', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _category,
                items: [
                  for (final key in expenseCategoryKeys)
                    DropdownMenuItem(
                      value: key,
                      child: Text(expenseCategoryLabel(key)),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _category = value);
                },
                decoration: const InputDecoration(
                  labelText: 'التصنيف',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              if (_category == 'suppliers') ...[
                const Text(
                  'فواتير الموردين تُسجَّل كنفس نافذة المشتريات (مخزون، حركة يومية، حساب مورد) بدون تكرار هنا.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: InventoryTheme.burgundy,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  ),
                  onPressed: () async {
                    final open = widget.onOpenSupplierInvoice;
                    Navigator.pop(context);
                    await open();
                  },
                  icon: const Icon(Icons.receipt_long_outlined, color: Colors.white),
                  label: const Text(
                    'فاتورة مورد — نموذج موحّد',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'العنوان',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ (د.ك)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('التاريخ: ${_date.toIso8601String().sliceDate()}'),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
                ),
                TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6B1124)),
                  onPressed: _submit,
                  child: const Text('حفظ'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

extension on String {
  String sliceDate() => length >= 10 ? substring(0, 10) : this;
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.compact,
    required this.onDelete,
  });

  final ExpenseRecord expense;
  final bool compact;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                expense.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (expense.isCashDrawerSource)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Chip(
                  label: Text('درج كاشير'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${expenseCategoryLabel(expense.category)} · ${expense.date}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xFF666666)),
        ),
        if (expense.notes.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            expense.notes,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    final amount = Text(
      '${expense.amount.toStringAsFixed(3)} د.ك',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        color: Color(0xFF6B1124),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.brandMaroon.withValues(alpha: 0.12),
        ),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                details,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: amount),
                    IconButton(
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: 12),
                amount,
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
    );
  }
}

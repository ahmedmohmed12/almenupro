import 'package:flutter/material.dart';

import '../../../models/cashier_shift_expense.dart';
import '../../../models/shift_session.dart';
import '../../../services/pos_operations_service.dart';

class PosDrawerExpensesPage extends StatefulWidget {
  const PosDrawerExpensesPage({super.key, required this.shift});

  final ShiftSession shift;

  @override
  State<PosDrawerExpensesPage> createState() => _PosDrawerExpensesPageState();
}

class _PosDrawerExpensesPageState extends State<PosDrawerExpensesPage> {
  var _loading = true;
  var _saving = false;
  String? _error;
  List<CashierShiftExpense> _expenses = const [];
  List<CashierExpenseCategory> _categories = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await PosOperationsService.instance
          .fetchShiftDrawerExpenses(widget.shift.id);
      if (!mounted) return;
      setState(() {
        _expenses = data.expenses;
        _categories = data.categories;
        _loading = false;
      });
      await PosOperationsService.instance.fetchCurrentShift(
        cashierId: widget.shift.cashierId,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openEditor([CashierShiftExpense? existing]) async {
    var categoryId = existing?.categoryId ?? (_categories.isNotEmpty ? _categories.first.id : 'other');
    final amountController = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(3) : '',
    );
    final noteController = TextEditingController(text: existing?.note ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'مصروف من الدرج' : 'تعديل المصروف'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: categoryId,
                decoration: const InputDecoration(labelText: 'البند'),
                items: (_categories.isNotEmpty
                        ? _categories
                        : const [
                            CashierExpenseCategory(id: 'other', labelAr: 'أخرى'),
                          ])
                    .map(
                      (row) => DropdownMenuItem(
                        value: row.id,
                        child: Text(row.labelAr),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) categoryId = value;
                },
              ),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'المبلغ (د.ك)',
                ),
              ),
              TextField(
                controller: noteController,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'ملاحظة'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  if (saved != true || !mounted) {
      amountController.dispose();
      noteController.dispose();
      return;
    }
    final amount = double.tryParse(amountController.text.trim());
    amountController.dispose();
    noteController.dispose();
    final noteText = noteController.text;
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مبلغاً صحيحاً')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      if (existing == null) {
        await PosOperationsService.instance.createShiftDrawerExpense(
          shiftId: widget.shift.id,
          categoryId: categoryId,
          amount: amount,
          note: noteText,
        );
      } else {
        await PosOperationsService.instance.patchShiftDrawerExpense(
          shiftId: widget.shift.id,
          expenseId: existing.id,
          body: {
            'categoryId': categoryId,
            'amount': amount,
            'note': noteText,
          },
        );
      }
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(CashierShiftExpense expense) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المصروف؟'),
        content: const Text('سيُعاد المبلغ إلى النقد المتوقع في الدرج'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      await PosOperationsService.instance.deleteShiftDrawerExpense(
        shiftId: widget.shift.id,
        expenseId: expense.id,
      );
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = PosOperationsService.instance.activeShift?.summary ?? widget.shift.summary;
    return Scaffold(
      appBar: AppBar(
        title: const Text('مصروفات درج الكاشير'),
        actions: [
          IconButton(onPressed: _loading ? null : _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: widget.shift.isOpen
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('مصروف جديد'),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ملخص الدرج (الوردية ${widget.shift.id})'),
                        const SizedBox(height: 8),
                        Text('معلّق: ${summary.pendingDrawerExpenses.toStringAsFixed(3)} د.ك'),
                        Text('معتمد: ${summary.approvedDrawerExpenses.toStringAsFixed(3)} د.ك'),
                        Text('مرفوض (عجز): ${summary.cashShortageFromRejectedExpenses.toStringAsFixed(3)} د.ك'),
                        const SizedBox(height: 8),
                        Text(
                          'النقد المتوقع: ${summary.expectedCash.toStringAsFixed(3)} د.ك',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                if (_expenses.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('لا مصروفات مسجّلة في هذه الوردية')),
                  )
                else
                  ..._expenses.map((expense) {
                    final statusColor = switch (expense.status) {
                      'approved' => Colors.green,
                      'rejected' => Colors.red,
                      _ => Colors.orange,
                    };
                    return Card(
                      child: ListTile(
                        title: Text(
                          '${cashierExpenseCategoryLabelAr(expense.categoryId, _categories)} — ${expense.amount.toStringAsFixed(3)} د.ك',
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (expense.note.isNotEmpty) Text(expense.note),
                            Text(
                              cashierExpenseStatusLabelAr(expense.status),
                              style: TextStyle(color: statusColor, fontWeight: FontWeight.w600),
                            ),
                            if (expense.rejectionReason != null &&
                                expense.rejectionReason!.isNotEmpty)
                              Text('سبب الرفض: ${expense.rejectionReason}'),
                          ],
                        ),
                        trailing: expense.isPending
                            ? PopupMenuButton<String>(
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _openEditor(expense);
                                  } else if (action == 'delete') {
                                    _delete(expense);
                                  }
                                },
                                itemBuilder: (context) => const [
                                  PopupMenuItem(value: 'edit', child: Text('تعديل')),
                                  PopupMenuItem(value: 'delete', child: Text('حذف')),
                                ],
                              )
                            : null,
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
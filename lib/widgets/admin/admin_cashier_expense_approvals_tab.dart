import 'package:flutter/material.dart';

import '../../models/cashier_shift_expense.dart';
import '../../services/api_service.dart';
import 'admin_cashier_expense_approval_tiles.dart';

class AdminCashierExpenseApprovalsTab extends StatefulWidget {
  const AdminCashierExpenseApprovalsTab({super.key});

  @override
  State<AdminCashierExpenseApprovalsTab> createState() =>
      _AdminCashierExpenseApprovalsTabState();
}

class _AdminCashierExpenseApprovalsTabState
    extends State<AdminCashierExpenseApprovalsTab> {
  var _loading = true;
  var _busy = false;
  String? _error;
  List<CashierShiftExpense> _pending = const [];
  List<CashierExpenseCategory> _categories = const [];
  String _cashierFilter = '';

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
      final data = await ApiService.instance.fetchPendingCashierExpenseApprovals(
        cashierId: _cashierFilter.trim().isEmpty ? null : _cashierFilter.trim(),
      );
      if (!mounted) return;
      setState(() {
        _pending = data.expenses;
        _categories = data.categories;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _approve(CashierShiftExpense expense) async {
    setState(() => _busy = true);
    try {
      await ApiService.instance.approveCashierDrawerExpense(expense.id);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم اعتماد المصروف وترحيله للحسابات')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(CashierShiftExpense expense) async {
    final reasonController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('رفض المصروف'),
        content: TextField(
          controller: reasonController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'سبب الرفض'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('رفض')),
        ],
      ),
    );
    if (ok != true || reasonController.text.trim().length < 3) {
      reasonController.dispose();
      return;
    }
    final reason = reasonController.text.trim();
    reasonController.dispose();
    setState(() => _busy = true);
    try {
      await ApiService.instance.rejectCashierDrawerExpense(expense.id, reason: reason);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم الرفض — يُسجَّل كعجز نقدي على الوردية')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'فلتر كاشير (معرّف)',
                    isDense: true,
                  ),
                  onSubmitted: (value) {
                    _cashierFilter = value;
                    _reload();
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _loading || _busy ? null : _reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Text(_error!))
                  : AdminCashierExpenseApprovalTiles(
                      expenses: _pending,
                      categories: _categories,
                      busy: _busy,
                      onApprove: _approve,
                      onReject: _reject,
                    ),
        ),
      ],
    );
  }
}
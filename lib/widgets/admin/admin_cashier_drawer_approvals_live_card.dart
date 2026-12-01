import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/cashier_shift_expense.dart';
import '../../services/api_service.dart';
import '../../services/cashier_drawer_expense_monitor_service.dart';
import 'admin_cashier_expense_approval_tiles.dart';

const _burgundy = Color(0xFF6B1124);
const _orangeBorder = Color(0xFFFF9F43);

/// Compact pending cashier drawer approvals on the manager live desk.
class AdminCashierDrawerApprovalsLiveCard extends StatefulWidget {
  const AdminCashierDrawerApprovalsLiveCard({super.key});

  @override
  State<AdminCashierDrawerApprovalsLiveCard> createState() =>
      _AdminCashierDrawerApprovalsLiveCardState();
}

class _AdminCashierDrawerApprovalsLiveCardState
    extends State<AdminCashierDrawerApprovalsLiveCard> {
  final _monitor = CashierDrawerExpenseMonitorService.instance;
  var _busy = false;
  var _expanded = true;

  @override
  void initState() {
    super.initState();
    _monitor.addListener(_rebuild);
    if (!_monitor.isRunning) {
      unawaited(_monitor.start());
    }
  }

  @override
  void dispose() {
    _monitor.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _approve(CashierShiftExpense expense) async {
    setState(() => _busy = true);
    try {
      await ApiService.instance.approveCashierDrawerExpense(expense.id);
      await _monitor.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم اعتماد المصروف')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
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
      await _monitor.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم الرفض')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _monitor.pendingCount;
    final visible = _monitor.pending;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: count > 0 ? _burgundy : _orangeBorder, width: count > 0 ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.savings_outlined,
                        color: count > 0 ? _burgundy : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'اعتماد درج الكاشير',
                          style: TextStyle(fontWeight: FontWeight.w800, color: _burgundy),
                        ),
                      ),
                      if (count > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _burgundy.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$count معلّق',
                            style: const TextStyle(
                              color: _burgundy,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: 'تحديث',
                        onPressed: _busy ? null : () => _monitor.refresh(),
                        icon: const Icon(Icons.refresh, size: 20),
                      ),
                      Icon(
                        _expanded ? Icons.expand_less : Icons.expand_more,
                        color: const Color(0xFF64748B),
                      ),
                    ],
                  ),
                ),
              ),
              if (_expanded)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: count > 3 ? 280 : (count == 0 ? 56 : 220),
                  ),
                  child: SingleChildScrollView(
                    child: AdminCashierExpenseApprovalTiles(
                      expenses: visible,
                      categories: _monitor.categories,
                      busy: _busy,
                      compact: true,
                      onApprove: _approve,
                      onReject: _reject,
                    ),
                  ),
                ),
              if (_expanded && count > 3)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'يعرض ${_monitor.pending.length} مصروفات — راجع تبويب المصاريف للقائمة الكاملة',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';

import '../../models/cashier_shift_expense.dart';

/// Shared approve/reject row cards for drawer expense approvals.
class AdminCashierExpenseApprovalTiles extends StatelessWidget {
  const AdminCashierExpenseApprovalTiles({
    super.key,
    required this.expenses,
    required this.categories,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    this.compact = false,
  });

  final List<CashierShiftExpense> expenses;
  final List<CashierExpenseCategory> categories;
  final bool busy;
  final Future<void> Function(CashierShiftExpense expense) onApprove;
  final Future<void> Function(CashierShiftExpense expense) onReject;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(compact ? 8 : 16),
        child: const Center(child: Text('لا مصروفات معلّقة من درج الكاشير')),
      );
    }
    return ListView.separated(
      shrinkWrap: compact,
      physics: compact ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.all(compact ? 8 : 16),
      itemCount: expenses.length,
      separatorBuilder: (_, __) => SizedBox(height: compact ? 6 : 10),
      itemBuilder: (context, index) {
        final expense = expenses[index];
        return Material(
          color: compact ? const Color(0xFFF8FAFC) : null,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${cashierExpenseCategoryLabelAr(expense.categoryId, categories)} — ${expense.amount.toStringAsFixed(3)} د.ك',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                if (expense.cashierName.isNotEmpty)
                  Text(
                    'كاشير: ${expense.cashierName}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                if (compact)
                  Text(
                    'وردية: …${expense.shiftId.length > 6 ? expense.shiftId.substring(expense.shiftId.length - 6) : expense.shiftId}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  )
                else
                  Text('وردية: ${expense.shiftId}'),
                if (expense.note.isNotEmpty)
                  Text(
                    expense.note,
                    maxLines: compact ? 2 : null,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: busy ? null : () => onApprove(expense),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6B1124),
                        minimumSize: Size(compact ? 88 : 96, compact ? 36 : 40),
                      ),
                      child: const Text('اعتماد'),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : () => onReject(expense),
                      child: const Text('رفض'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
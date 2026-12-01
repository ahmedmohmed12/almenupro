import 'package:flutter/material.dart';

import '../../models/wamd_payment.dart';

class AdminWamdApprovalTiles extends StatelessWidget {
  const AdminWamdApprovalTiles({
    super.key,
    required this.payments,
    required this.onApprove,
    required this.onReject,
    this.busy = false,
  });

  final List<WamdPayment> payments;
  final void Function(WamdPayment payment) onApprove;
  final void Function(WamdPayment payment) onReject;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: payments.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final row = payments[index];
        final cashier =
            row.cashierName.trim().isNotEmpty ? row.cashierName.trim() : row.cashierId;
        final invoice = row.invoiceNumber?.trim();
        final created = row.createdAt != null
            ? DateTime.tryParse(row.createdAt!)?.toLocal().toString().substring(0, 16)
            : '';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  invoice != null && invoice.isNotEmpty
                      ? 'فاتورة $invoice'
                      : 'طلب ${row.orderId}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text('المبلغ: ${row.amount.toStringAsFixed(3)} د.ك'),
                Text('الكاشير: $cashier'),
                if (created != null && created.isNotEmpty) Text('الوقت: $created'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy ? null : () => onApprove(row),
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('تأكيد الاستلام'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : () => onReject(row),
                        icon: const Icon(Icons.block),
                        label: const Text('رفض'),
                      ),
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
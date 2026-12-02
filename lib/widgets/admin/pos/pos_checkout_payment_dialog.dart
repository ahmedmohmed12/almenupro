import 'package:flutter/material.dart';

import '../../../l10n/app_strings.dart';
import 'pos_split_cash_knet_fields.dart';
import 'pos_theme.dart';

enum PosCheckoutPaymentDialogResult { pay, hold, cancelled }

Future<PosCheckoutPaymentDialogResult?> showPosCheckoutPaymentDialog({
  required BuildContext context,
  required double grandTotal,
  required PosPayMode initialMode,
  required TextEditingController splitCashController,
  required TextEditingController splitKnetController,
  required bool splitPaymentReady,
  required bool canHoldPickup,
  required bool isSettlingHeldPickup,
  required ValueChanged<PosPayMode> onPayModeChanged,
  required VoidCallback onSyncPaymentMethod,
  required VoidCallback onSplitFieldsChanged,
}) {
  return showDialog<PosCheckoutPaymentDialogResult>(
    context: context,
    barrierDismissible: true,
    builder: (context) => _PosCheckoutPaymentDialog(
      grandTotal: grandTotal,
      initialMode: initialMode,
      splitCashController: splitCashController,
      splitKnetController: splitKnetController,
      splitPaymentReady: splitPaymentReady,
      canHoldPickup: canHoldPickup,
      isSettlingHeldPickup: isSettlingHeldPickup,
      onPayModeChanged: onPayModeChanged,
      onSyncPaymentMethod: onSyncPaymentMethod,
      onSplitFieldsChanged: onSplitFieldsChanged,
    ),
  );
}

class _PosCheckoutPaymentDialog extends StatefulWidget {
  const _PosCheckoutPaymentDialog({
    required this.grandTotal,
    required this.initialMode,
    required this.splitCashController,
    required this.splitKnetController,
    required this.splitPaymentReady,
    required this.canHoldPickup,
    required this.isSettlingHeldPickup,
    required this.onPayModeChanged,
    required this.onSyncPaymentMethod,
    required this.onSplitFieldsChanged,
  });

  final double grandTotal;
  final PosPayMode initialMode;
  final TextEditingController splitCashController;
  final TextEditingController splitKnetController;
  final bool splitPaymentReady;
  final bool canHoldPickup;
  final bool isSettlingHeldPickup;
  final ValueChanged<PosPayMode> onPayModeChanged;
  final VoidCallback onSyncPaymentMethod;
  final VoidCallback onSplitFieldsChanged;

  @override
  State<_PosCheckoutPaymentDialog> createState() =>
      _PosCheckoutPaymentDialogState();
}

class _PosCheckoutPaymentDialogState extends State<_PosCheckoutPaymentDialog> {
  late PosPayMode _mode = widget.initialMode;

  void _select(PosPayMode mode) {
    setState(() => _mode = mode);
    widget.onPayModeChanged(mode);
    widget.onSyncPaymentMethod();
    if (mode == PosPayMode.split &&
        widget.splitCashController.text.trim().isEmpty) {
      widget.splitCashController.text = '0.000';
      widget.splitKnetController.text = widget.grandTotal.toStringAsFixed(3);
      widget.onSplitFieldsChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
  final title = widget.isSettlingHeldPickup
        ? s.tr('إغلاق الفاتورة / دفع', 'Close invoice / pay')
        : s.tr('دفع / فاتورة', 'Pay / invoice');

    return AlertDialog(
      backgroundColor: PosTheme.surface,
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w900,
          color: PosTheme.headerMaroon,
        ),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.tr('الإجمالي', 'Total'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    '${widget.grandTotal.toStringAsFixed(3)} د.ك',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                      color: PosTheme.orange,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _PayChip(
                      label: s.cash,
                      icon: Icons.payments_outlined,
                      color: const Color(0xFF059669),
                      selected: _mode == PosPayMode.cash,
                      onTap: () => _select(PosPayMode.cash),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PayChip(
                      label: 'K-Net',
                      icon: Icons.credit_card,
                      color: const Color(0xFF2563EB),
                      selected: _mode == PosPayMode.knet,
                      onTap: () => _select(PosPayMode.knet),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _PayChip(
                label: s.tr('ومض', 'Wamd'),
                icon: Icons.flash_on_outlined,
                color: const Color(0xFF0D9488),
                selected: _mode == PosPayMode.wamd,
                onTap: () => _select(PosPayMode.wamd),
              ),
              if (_mode == PosPayMode.wamd) ...[
                const SizedBox(height: 8),
                Text(
                  s.tr(
                    'تُغلق الفاتورة فوراً وتُحسب المبيعات بعد اعتماد المدير.',
                    'Invoice closes now; sales count after manager approval.',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: PosTheme.orange,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              _PayChip(
                label: s.tr('تقسيم (كاش + كي نت)', 'Split (Cash + K-Net)'),
                icon: Icons.call_split,
                color: const Color(0xFF7C3AED),
                selected: _mode == PosPayMode.split,
                onTap: () => _select(PosPayMode.split),
              ),
              if (_mode == PosPayMode.split) ...[
                const SizedBox(height: 10),
                PosSplitCashKnetFields(
                  total: widget.grandTotal,
                  cashController: widget.splitCashController,
                  knetController: widget.splitKnetController,
                  onChanged: () {
                    widget.onSplitFieldsChanged();
                    setState(() {});
                  },
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(PosCheckoutPaymentDialogResult.cancelled),
          child: Text(s.tr('إلغاء', 'Cancel')),
        ),
        if (widget.canHoldPickup)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: PosTheme.headerMaroon,
              side: const BorderSide(color: PosTheme.headerMaroon),
            ),
            onPressed: () =>
                Navigator.of(context).pop(PosCheckoutPaymentDialogResult.hold),
            child: Text(
              s.tr('تعليق الفاتورة', 'Hold invoice'),
              textAlign: TextAlign.center,
            ),
          ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: PosTheme.green,
            foregroundColor: Colors.white,
          ),
          onPressed: widget.splitPaymentReady
              ? () => Navigator.of(context).pop(PosCheckoutPaymentDialogResult.pay)
              : null,
          child: Text(
            s.tr('إتمام الدفع والطباعة', 'Pay & print'),
          ),
        ),
      ],
    );
  }
}

class _PayChip extends StatelessWidget {
  const _PayChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color : PosTheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : PosTheme.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? Colors.white : color, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: selected ? Colors.white : PosTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
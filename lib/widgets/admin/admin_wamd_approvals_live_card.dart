import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/wamd_payment.dart';
import '../../services/api_service.dart';
import '../../services/wamd_payment_monitor_service.dart';
import 'admin_wamd_approval_tiles.dart';

const _burgundy = Color(0xFF6B1124);

class AdminWamdApprovalsLiveCard extends StatefulWidget {
  const AdminWamdApprovalsLiveCard({super.key});

  @override
  State<AdminWamdApprovalsLiveCard> createState() =>
      _AdminWamdApprovalsLiveCardState();
}

class _AdminWamdApprovalsLiveCardState extends State<AdminWamdApprovalsLiveCard> {
  final _monitor = WamdPaymentMonitorService.instance;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _monitor.addListener(_rebuild);
    if (!_monitor.isRunning) unawaited(_monitor.start());
  }

  @override
  void dispose() {
    _monitor.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _approve(WamdPayment payment) async {
    setState(() => _busy = true);
    try {
      await ApiService.instance.approveWamdPayment(payment.id);
      await _monitor.refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(WamdPayment payment) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('رفض ومض'),
          content: TextField(
            controller: controller,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'سبب الرفض'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('رفض'),
            ),
          ],
        );
      },
    );
    if (reason == null || reason.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ApiService.instance.rejectWamdPayment(payment.id, reason: reason);
      await _monitor.refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _monitor.pending.take(5).toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    return Card(
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: _burgundy, width: 1.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ومض بانتظار الاعتماد',
              style: TextStyle(fontWeight: FontWeight.w800, color: _burgundy),
            ),
            const SizedBox(height: 8),
            AdminWamdApprovalTiles(
              payments: pending,
              busy: _busy,
              onApprove: _approve,
              onReject: _reject,
            ),
          ],
        ),
      ),
    );
  }
}
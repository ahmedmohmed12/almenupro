import 'package:flutter/material.dart';

import '../../models/wamd_payment.dart';
import '../../services/api_service.dart';
import 'admin_wamd_approval_tiles.dart';

class AdminWamdApprovalsTab extends StatefulWidget {
  const AdminWamdApprovalsTab({super.key});

  @override
  State<AdminWamdApprovalsTab> createState() => _AdminWamdApprovalsTabState();
}

class _AdminWamdApprovalsTabState extends State<AdminWamdApprovalsTab> {
  var _loading = true;
  var _busy = false;
  String? _error;
  List<WamdPayment> _pending = const [];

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
      final data = await ApiService.instance.fetchPendingWamdApprovals();
      if (!mounted) return;
      setState(() {
        _pending = data;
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

  Future<void> _approve(WamdPayment payment) async {
    setState(() => _busy = true);
    try {
      await ApiService.instance.approveWamdPayment(payment.id);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تأكيد استلام ومض وإدراج المبيعات')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(WamdPayment payment) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد رفض ومض'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سيتم استبعاد ${payment.amount.toStringAsFixed(3)} د.ك من المبيعات المؤكدة '
              'وتسجيل مديونية على الكاشير ${payment.cashierName.isNotEmpty ? payment.cashierName : payment.cashierId} '
              'للخصم من الراتب.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'سبب الرفض',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('رفض وتسجيل مديونية'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final reason = reasonController.text.trim();
    if (reason.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سبب الرفض مطلوب')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ApiService.instance.rejectWamdPayment(payment.id, reason: reason);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم رفض العملية وتسجيل المديونية')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      reasonController.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text(
              'مراجعة دفع ومض',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'تحديث',
              onPressed: _busy ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'العمليات المعلّقة لا تدخل المبيعات أو النقد المتوقع حتى يعتمدها المدير.',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.red))
        else if (_pending.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('لا توجد عمليات ومض معلّقة حالياً.'),
          )
        else
          AdminWamdApprovalTiles(
            payments: _pending,
            busy: _busy,
            onApprove: _approve,
            onReject: _reject,
          ),
      ],
    );
  }
}
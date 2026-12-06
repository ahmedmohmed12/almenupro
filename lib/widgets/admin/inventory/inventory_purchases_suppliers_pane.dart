import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/inventory_api_service.dart';
import 'inventory_purchase_invoice_sheet.dart';
import 'inventory_theme.dart';

class _PurchaseLineDraft {
  _PurchaseLineDraft({this.itemId})
      : qtyController = TextEditingController(text: '1'),
        costController = TextEditingController(text: '0');
  String? itemId;
  final TextEditingController qtyController;
  final TextEditingController costController;
}

/// Suppliers, purchase invoices, and low-stock reorder helper.
class InventoryPurchasesSuppliersPane extends StatefulWidget {
  const InventoryPurchasesSuppliersPane({
    super.key,
    required this.restaurantId,
    required this.stockItems,
    required this.onRefresh,
  });

  final String restaurantId;
  final List<Map<String, dynamic>> stockItems;
  final Future<void> Function() onRefresh;

  @override
  State<InventoryPurchasesSuppliersPane> createState() =>
      _InventoryPurchasesSuppliersPaneState();
}

class _InventoryPurchasesSuppliersPaneState
    extends State<InventoryPurchasesSuppliersPane> {
  var _loading = true;
  List<Map<String, dynamic>> _suppliers = const [];
  List<Map<String, dynamic>> _purchases = const [];
  List<Map<String, dynamic>> _shortages = const [];

  List<Map<String, dynamic>> get _rawItems => widget.stockItems
      .where((row) => (row['itemType']?.toString() ?? 'RAW') == 'RAW')
      .where((row) => row['isActive'] != false)
      .toList();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        InventoryApiService.instance.fetchSuppliers(restaurantId: widget.restaurantId),
        InventoryApiService.instance.fetchPurchases(restaurantId: widget.restaurantId),
        InventoryApiService.instance.fetchLowStockItems(restaurantId: widget.restaurantId),
      ]);
      if (!mounted) return;
      setState(() {
        _suppliers = results[0];
        _purchases = results[1];
        _shortages = results[2];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _afterMutation() async {
    await _reload();
    await widget.onRefresh();
  }

  Future<Map<String, dynamic>?> _showSupplierForm({
    Map<String, dynamic>? existing,
  }) =>
      showInventorySupplierFormDialog(
        context: context,
        restaurantId: widget.restaurantId,
        existing: existing,
      );

  Future<void> _addSupplier() async {
    final created = await _showSupplierForm();
    if (created != null) await _afterMutation();
  }

  Future<void> _editSupplier(Map<String, dynamic> supplier) async {
    final updated = await _showSupplierForm(existing: supplier);
    if (updated != null) await _afterMutation();
  }

  Future<void> _deleteSupplier(Map<String, dynamic> supplier) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المورد'),
        content: Text('حذف «${supplier['name']}»؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await InventoryApiService.instance.deleteSupplier(
        '${supplier['id']}',
        restaurantId: widget.restaurantId,
      );
      await _afterMutation();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  List<_PurchaseLineDraft> _linesFromShortages() {
    return _shortages.map((row) {
      final id = row['id']?.toString();
      final current = (row['currentQty'] as num?)?.toDouble() ?? 0;
      final minLevel = (row['minStockAlert'] as num?)?.toDouble() ??
          (row['minLevel'] as num?)?.toDouble() ??
          0;
      final suggest = (minLevel - current).clamp(1.0, minLevel > 0 ? minLevel * 2 : 10);
      final line = _PurchaseLineDraft(itemId: id);
      line.qtyController.text = suggest.toStringAsFixed(suggest == suggest.roundToDouble() ? 0 : 3);
      final lastCost = (row['lastPurchaseUnitCostPurchaseUom'] as num?)?.toDouble() ??
          (row['avgCost'] as num?)?.toDouble() ??
          0;
      if (lastCost > 0) {
        line.costController.text = lastCost.toStringAsFixed(3);
      }
      return line;
    }).toList();
  }

  Future<void> _showPurchaseDialog({List<_PurchaseLineDraft>? seedLines}) async {
    if (_rawItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد مواد خام لإضافتها للفاتورة')),
      );
      return;
    }

    final seeds = seedLines
        ?.map(
          (line) => InventoryPurchaseLineSeed(
            itemId: line.itemId,
            qty: line.qtyController.text,
            cost: line.costController.text,
          ),
        )
        .toList();

    final ok = await showInventoryPurchaseInvoiceSheet(
      context: context,
      restaurantId: widget.restaurantId,
      stockItems: _rawItems,
      suppliers: _suppliers,
      reloadSuppliers: () =>
          InventoryApiService.instance.fetchSuppliers(restaurantId: widget.restaurantId),
      onSuccess: () => _afterMutation(),
      saveMode: InventoryPurchaseSaveMode.draftAndApprove,
      seedLines: seeds,
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم اعتماد فاتورة الشراء وتحديث المخزون والتكلفة')),
      );
    }
  }

  Future<void> _showSupplierPayment(Map<String, dynamic> supplier) async {
    final remaining = (supplier['totalRemaining'] as num?)?.toDouble() ?? 0;
    if (remaining <= 0.0005) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يوجد رصيد مستحق على هذا المورد')),
      );
      return;
    }
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var fullSettlement = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final parsed = double.tryParse(amountCtrl.text.replaceAll(',', '.'));
          final valid = fullSettlement || (parsed != null && parsed > 0 && parsed <= remaining + 0.0005);
          return AlertDialog(
            title: Text('سداد للمورد: ${supplier['name']}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('المتبقي الحالي: ${remaining.toStringAsFixed(3)} د.ك'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تسوية كاملة'),
                  value: fullSettlement,
                  onChanged: (v) => setLocal(() => fullSettlement = v),
                ),
                if (!fullSettlement)
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'مبلغ الدفعة (د.ك)',
                      hintText: remaining.toStringAsFixed(3),
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة'),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(ctx, true) : null,
                child: Text(fullSettlement ? 'تسوية كاملة' : 'تسجيل الدفعة'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    try {
      await InventoryApiService.instance.recordSupplierPayment(
        '${supplier['id']}',
        {
          if (fullSettlement) 'fullSettlement': true,
          if (!fullSettlement)
            'amount': double.tryParse(amountCtrl.text.replaceAll(',', '.')),
          if (noteCtrl.text.trim().isNotEmpty) 'note': noteCtrl.text.trim(),
        },
        restaurantId: widget.restaurantId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث سداد المورد')),
      );
      await _afterMutation();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  static bool _isClosed(Map<String, dynamic> row) {
    final status = row['status']?.toString().toUpperCase() ?? '';
    return status == 'CLOSED' || status == 'APPROVED';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: InventoryTheme.burgundy));
    }

    final sortedPurchases = [..._purchases]..sort((a, b) {
        final da = DateTime.tryParse(a['createdAt']?.toString() ?? '') ??
            DateTime.tryParse(a['purchaseDate']?.toString() ?? '') ??
            DateTime(1970);
        final db = DateTime.tryParse(b['createdAt']?.toString() ?? '') ??
            DateTime.tryParse(b['purchaseDate']?.toString() ?? '') ??
            DateTime(1970);
        return db.compareTo(da);
      });

    return RefreshIndicator(
      onRefresh: _afterMutation,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFFFFF7ED),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'النواقص الجاهزة للشراء',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _shortages.isEmpty
                        ? 'لا توجد مواد عند الحد الأدنى حالياً.'
                        : '${_shortages.length} مادة تحتاج تعبئة مخزون',
                    style: const TextStyle(color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 10),
                  if (_shortages.isNotEmpty)
                    ..._shortages.take(8).map(
                          (row) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(row['name']?.toString() ?? ''),
                            subtitle: Text(
                              'المتوفر: ${(row['currentQty'] as num?)?.toStringAsFixed(3) ?? '0'} · '
                              'الحد: ${(row['minStockAlert'] as num?)?.toStringAsFixed(3) ?? (row['minLevel'] as num?)?.toStringAsFixed(3) ?? '0'}',
                            ),
                          ),
                        ),
                  const SizedBox(height: 4),
                  FilledButton.icon(
                    onPressed: _shortages.isEmpty
                        ? null
                        : () => _showPurchaseDialog(seedLines: _linesFromShortages()),
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('إنشاء فاتورة من النواقص'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'الموردون',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              FilledButton.icon(
                onPressed: _addSupplier,
                style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('إضافة مورد'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_suppliers.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('لا يوجد موردون بعد. أضف مورداً لربط فواتير الشراء والسداد.'),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _addSupplier,
                      style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('إضافة مورد'),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._suppliers.map(
              (row) {
                final total = (row['totalPurchases'] as num?)?.toDouble() ?? 0;
                final paid = (row['totalPaid'] as num?)?.toDouble() ?? 0;
                final due = (row['totalRemaining'] as num?)?.toDouble() ?? 0;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    row['name']?.toString() ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  if ((row['phone']?.toString() ?? '').isNotEmpty)
                                    Text(row['phone']?.toString() ?? ''),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'تعديل',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editSupplier(row),
                            ),
                            IconButton(
                              tooltip: 'حذف',
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () => _deleteSupplier(row),
                            ),
                          ],
                        ),
                        Text(
                          'مشتريات: ${total.toStringAsFixed(3)} · مدفوع: ${paid.toStringAsFixed(3)} · متبقي: ${due.toStringAsFixed(3)} د.ك',
                          style: TextStyle(
                            fontWeight: due > 0.0005 ? FontWeight.w700 : FontWeight.w500,
                            color: due > 0.0005
                                ? const Color(0xFFB45309)
                                : const Color(0xFF64748B),
                          ),
                        ),
                        if (due > 0.0005)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              onPressed: () => _showSupplierPayment(row),
                              icon: const Icon(Icons.payments_outlined, size: 18),
                              label: const Text('تسجيل دفعة / تسوية'),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'فواتير الشراء',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _showPurchaseDialog(),
                icon: const Icon(Icons.receipt_long),
                label: const Text('فاتورة جديدة'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (sortedPurchases.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('لا توجد فواتير شراء مسجّلة بعد.'),
              ),
            )
          else
            ...sortedPurchases.take(30).map((row) {
              final closed = _isClosed(row);
              final total =
                  (row['totalWithTax'] as num?)?.toDouble() ?? (row['subtotal'] as num?)?.toDouble() ?? 0;
              final due = (row['amountDue'] as num?)?.toDouble();
              final lineCount = (row['lines'] as List?)?.length ?? 0;
              return Card(
                child: ListTile(
                  title: Text(
                    '${row['vendorName'] ?? 'مورد'} — ${total.toStringAsFixed(3)} د.ك',
                  ),
                  subtitle: Text(
                    '${row['purchaseDate'] ?? row['createdAt'] ?? ''} · $lineCount بند · '
                    '${closed ? 'معتمدة' : 'مسودة'}'
                    '${due != null && due > 0.0005 ? ' · متبقي ${due.toStringAsFixed(3)} د.ك' : ''}',
                  ),
                  leading: Icon(
                    closed ? Icons.check_circle : Icons.pending_outlined,
                    color: closed ? Colors.green : Colors.orange,
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
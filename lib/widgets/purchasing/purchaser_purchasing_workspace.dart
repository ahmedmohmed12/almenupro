import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/admin_auth_service.dart';
import '../../services/inventory_api_service.dart';
import '../inventory/purchase_line_uom_fields.dart';

/// Dedicated Foodics-style purchasing screen for PURCHASER role staff.
class PurchaserPurchasingWorkspace extends StatefulWidget {
  const PurchaserPurchasingWorkspace({
    super.key,
    required this.restaurantId,
    required this.onLogout,
  });

  final String restaurantId;
  final VoidCallback onLogout;

  @override
  State<PurchaserPurchasingWorkspace> createState() =>
      _PurchaserPurchasingWorkspaceState();
}

class _PurchaserPurchasingWorkspaceState extends State<PurchaserPurchasingWorkspace> {
  static const burgundy = Color(0xFF6B1124);

  var _loading = true;
  String? _error;
  List<Map<String, dynamic>> _purchases = const [];
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Map<String, dynamic>? _itemMap(String? id) {
    if (id == null) return null;
    for (final row in _items) {
      if (row['id']?.toString() == id) return row;
    }
    return null;
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        InventoryApiService.instance.fetchPurchases(restaurantId: widget.restaurantId),
        InventoryApiService.instance.fetchItems(restaurantId: widget.restaurantId),
      ]);
      if (!mounted) return;
      setState(() {
        _purchases = results[0];
        _items = results[1];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _openEditor({Map<String, dynamic>? existing}) async {
    final vendorCtrl = TextEditingController(text: existing?['vendorName']?.toString() ?? '');
    final invoiceCtrl = TextEditingController(text: existing?['invoiceRef']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes']?.toString() ?? '');
    var purchaseDate = existing?['purchaseDate']?.toString() ??
        DateTime.now().toIso8601String().substring(0, 10);
    String? itemId = existing?['lines'] is List && (existing!['lines'] as List).isNotEmpty
        ? (existing['lines'] as List).first['itemId']?.toString()
        : (_items.isNotEmpty ? _items.first['id']?.toString() : null);
    final qtyCtrl = TextEditingController(
      text: existing?['lines'] is List && (existing!['lines'] as List).isNotEmpty
          ? '${(existing['lines'] as List).first['qtyInPurchaseUom'] ?? 1}'
          : '1',
    );
    final costCtrl = TextEditingController(
      text: existing?['lines'] is List && (existing!['lines'] as List).isNotEmpty
          ? '${(existing['lines'] as List).first['unitCostInPurchaseUom'] ?? 0}'
          : '0',
    );
    var purchaseUnitId = existing?['lines'] is List && (existing!['lines'] as List).isNotEmpty
        ? (existing['lines'] as List).first['purchaseUnitId']?.toString()
        : null;
    var lineTotal = 0.0;

    void recalc() {
      final q = double.tryParse(qtyCtrl.text) ?? 0;
      final c = double.tryParse(costCtrl.text) ?? 0;
      lineTotal = q * c;
    }

    recalc();
    final editing = existing != null;
    final purchaseId = existing?['id']?.toString() ?? '';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialog) {
          return AlertDialog(
            title: Text(editing ? 'تعديل فاتورة شراء' : 'فاتورة شراء جديدة'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: vendorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'المورد',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: invoiceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'رقم الفاتورة',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      initialValue: purchaseDate,
                      decoration: const InputDecoration(
                        labelText: 'تاريخ الفاتورة',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => purchaseDate = v,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _items.any((r) => r['id']?.toString() == itemId) ? itemId : null,
                      decoration: const InputDecoration(
                        labelText: 'مادة خام / تحضير',
                        border: OutlineInputBorder(),
                      ),
                      items: _items
                          .map(
                            (row) => DropdownMenuItem(
                              value: row['id']?.toString(),
                              child: Text(row['name']?.toString() ?? '—'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDialog(() {
                        itemId = v;
                        purchaseUnitId = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                    PurchaseLineUomFields(
                      item: _itemMap(itemId),
                      qtyController: qtyCtrl,
                      costController: costCtrl,
                      purchaseUnitId: purchaseUnitId,
                      onPurchaseUnitChanged: (v) => setDialog(() => purchaseUnitId = v),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'إجمالي السطر: ${lineTotal.toStringAsFixed(3)} د.ك',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: burgundy),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: burgundy),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(editing ? 'حفظ المسودة' : 'حفظ كمسودة'),
              ),
            ],
          );
        },
      ),
    );

    if (saved != true || itemId == null || !mounted) return;

    final payload = {
      'vendorName': vendorCtrl.text.trim(),
      'invoiceRef': invoiceCtrl.text.trim(),
      'notes': notesCtrl.text.trim(),
      'purchaseDate': purchaseDate,
      'branchId': widget.restaurantId,
      'lines': [
        {
          'itemId': itemId,
          'qtyInPurchaseUom': double.tryParse(qtyCtrl.text) ?? 0,
          'unitCostInPurchaseUom': double.tryParse(costCtrl.text) ?? 0,
          if (purchaseUnitId != null && purchaseUnitId!.isNotEmpty) 'purchaseUnitId': purchaseUnitId,
        },
      ],
    };

    try {
      if (editing) {
        await InventoryApiService.instance.patchPurchase(
          purchaseId,
          payload,
          restaurantId: widget.restaurantId,
        );
      } else {
        await InventoryApiService.instance.createPurchase(payload, restaurantId: widget.restaurantId);
      }
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _postPurchase(Map<String, dynamic> row) async {
    final id = row['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ترحيل الشراء؟'),
        content: const Text(
          'سيُحدَّث المخزون وAVCO فور الإغلاق. لا يمكن التراجع عن الترحيل.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إغلاق / ترحيل'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await InventoryApiService.instance.closePurchase(id, restaurantId: widget.restaurantId);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم ترحيل الشراء وتحديث المخزون')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  String _submitterLabel(Map<String, dynamic> row) {
    final by = row['submittedBy'];
    if (by is Map) {
      return by['staffName']?.toString() ?? by['staffId']?.toString() ?? '—';
    }
    return row['createdBy'] is Map
        ? (row['createdBy'] as Map)['staffName']?.toString() ?? '—'
        : '—';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F8),
        appBar: AppBar(
          backgroundColor: burgundy,
          foregroundColor: Colors.white,
          title: const Text('المشتريات / Purchasing'),
          actions: [
            IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
            IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: burgundy,
          onPressed: _items.isEmpty ? null : () => _openEditor(),
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('فاتورة جديدة'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: burgundy))
            : _error != null
                ? Center(child: Text(_error!, textAlign: TextAlign.center))
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _purchases.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final row = _purchases[index];
                      final status = row['status']?.toString() ?? 'DRAFT';
                      final closed = status.toUpperCase() == 'CLOSED';
                      return Card(
                        child: ListTile(
                          title: Text(row['vendorName']?.toString().isNotEmpty == true
                              ? row['vendorName'].toString()
                              : 'بدون مورد'),
                          subtitle: Text(
                            '${status == 'DRAFT' ? 'مسودة' : 'مُرحّل'} • '
                            'إجمالي ${row['totalWithTax'] ?? row['subtotal'] ?? 0} د.ك • '
                            'فرع ${row['branchId'] ?? widget.restaurantId}\n'
                            'بواسطة ${_submitterLabel(row)} • '
                            '${row['submittedAt'] ?? row['createdAt'] ?? ''}',
                          ),
                          isThreeLine: true,
                          trailing: closed
                              ? const Icon(Icons.check_circle, color: Colors.green)
                              : PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    if (action == 'edit') await _openEditor(existing: row);
                                    if (action == 'post') await _postPurchase(row);
                                  },
                                  itemBuilder: (context) => const [
                                    PopupMenuItem(value: 'edit', child: Text('تعديل')),
                                    PopupMenuItem(value: 'post', child: Text('إغلاق / ترحيل')),
                                  ],
                                ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

/// Thin wrapper used from [AdminDashboard] for purchaser-only sessions.
class PurchaserPurchasingScreen extends StatelessWidget {
  const PurchaserPurchasingScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final restaurantId = AdminAuthService.instance.restaurantId ?? '';
    return PurchaserPurchasingWorkspace(
      restaurantId: restaurantId,
      onLogout: onLogout,
    );
  }
}
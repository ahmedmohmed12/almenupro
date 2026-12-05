import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/inventory_api_service.dart';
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

  Future<void> _addSupplier() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مورد جديد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم المورد *'),
              ),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(labelText: 'الهاتف'),
                keyboardType: TextInputType.phone,
              ),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'ملاحظات'),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      await InventoryApiService.instance.createSupplier(
        {
          'name': nameCtrl.text.trim(),
          'phone': phoneCtrl.text.trim(),
          'notes': notesCtrl.text.trim(),
        },
        restaurantId: widget.restaurantId,
      );
      await _afterMutation();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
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
    if (_suppliers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف مورداً واحداً على الأقل قبل إنشاء فاتورة شراء')),
      );
      return;
    }
    if (_rawItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد مواد خام لإضافتها للفاتورة')),
      );
      return;
    }

    String? supplierId = _suppliers.first['id']?.toString();
    var purchaseDate = DateTime.now();
    final lines = seedLines ?? [_PurchaseLineDraft()];
    final noteCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          double invoiceTotal = 0;
          for (final line in lines) {
            final qty = double.tryParse(line.qtyController.text.replaceAll(',', '.')) ?? 0;
            final cost = double.tryParse(line.costController.text.replaceAll(',', '.')) ?? 0;
            invoiceTotal += qty * cost;
          }
          return AlertDialog(
            title: const Text('فاتورة شراء جديدة'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      value: supplierId,
                      decoration: const InputDecoration(labelText: 'المورد'),
                      items: _suppliers
                          .map(
                            (s) => DropdownMenuItem(
                              value: s['id']?.toString(),
                              child: Text(s['name']?.toString() ?? ''),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setLocal(() => supplierId = v),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('تاريخ الشراء'),
                      subtitle: Text(
                        '${purchaseDate.year}-${purchaseDate.month.toString().padLeft(2, '0')}-${purchaseDate.day.toString().padLeft(2, '0')}',
                      ),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: purchaseDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) setLocal(() => purchaseDate = picked);
                      },
                    ),
                    const Divider(),
                    ...lines.asMap().entries.map((entry) {
                      final index = entry.key;
                      final line = entry.value;
                      final qty = double.tryParse(
                            line.qtyController.text.replaceAll(',', '.'),
                          ) ??
                          0;
                      final cost = double.tryParse(
                            line.costController.text.replaceAll(',', '.'),
                          ) ??
                          0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            children: [
                              DropdownButtonFormField<String>(
                                value: line.itemId,
                                decoration: const InputDecoration(labelText: 'المادة الخام'),
                                items: _rawItems
                                    .map(
                                      (item) => DropdownMenuItem(
                                        value: item['id']?.toString(),
                                        child: Text(item['name']?.toString() ?? ''),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) => setLocal(() => line.itemId = v),
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: line.qtyController,
                                      keyboardType: const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                                      ],
                                      decoration: const InputDecoration(labelText: 'الكمية'),
                                      onChanged: (_) => setLocal(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: line.costController,
                                      keyboardType: const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'سعر الوحدة (د.ك)',
                                      ),
                                      onChanged: (_) => setLocal(() {}),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: lines.length > 1
                                        ? () => setLocal(() => lines.removeAt(index))
                                        : null,
                                    icon: const Icon(Icons.remove_circle_outline),
                                  ),
                                ],
                              ),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  'إجمالي البند: ${(qty * cost).toStringAsFixed(3)} د.ك',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    OutlinedButton.icon(
                      onPressed: () => setLocal(() => lines.add(_PurchaseLineDraft())),
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة بند'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'إجمالي الفاتورة: ${invoiceTotal.toStringAsFixed(3)} د.ك',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(labelText: 'ملاحظات'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ واعتماد'),
              ),
            ],
          );
        },
      ),
    );
    if (saved != true || supplierId == null) return;

    final supplier = _suppliers.firstWhere((s) => s['id']?.toString() == supplierId);
    final apiLines = <Map<String, dynamic>>[];
    for (final line in lines) {
      if (line.itemId == null || line.itemId!.isEmpty) continue;
      final qty = double.tryParse(line.qtyController.text.replaceAll(',', '.')) ?? 0;
      final cost = double.tryParse(line.costController.text.replaceAll(',', '.')) ?? 0;
      if (qty <= 0) continue;
      apiLines.add({
        'itemId': line.itemId,
        'qtyInPurchaseUom': qty,
        'unitCostInPurchaseUom': cost,
      });
    }
    if (apiLines.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف بنداً واحداً على الأقل بكمية صحيحة')),
      );
      return;
    }

    try {
      final dateStr =
          '${purchaseDate.year}-${purchaseDate.month.toString().padLeft(2, '0')}-${purchaseDate.day.toString().padLeft(2, '0')}';
      final created = await InventoryApiService.instance.createPurchase(
        {
          'supplierId': supplierId,
          'vendorName': supplier['name'],
          'purchaseDate': dateStr,
          'notes': noteCtrl.text.trim(),
          'lines': apiLines,
        },
        restaurantId: widget.restaurantId,
      );
      final purchaseId = created['id']?.toString();
      if (purchaseId == null || purchaseId.isEmpty) {
        throw Exception('لم يُنشأ أمر الشراء');
      }
      await InventoryApiService.instance.closePurchase(
        purchaseId,
        restaurantId: widget.restaurantId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم اعتماد فاتورة الشراء وتحديث المخزون والتكلفة')),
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
              FilledButton.tonalIcon(
                onPressed: _addSupplier,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('مورد'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_suppliers.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('لا يوجد موردون بعد. أضف مورداً لربط فواتير الشراء.'),
              ),
            )
          else
            ..._suppliers.map(
              (row) => Card(
                child: ListTile(
                  title: Text(row['name']?.toString() ?? ''),
                  subtitle: Text(
                    [
                      if ((row['phone']?.toString() ?? '').isNotEmpty) row['phone'],
                      if ((row['notes']?.toString() ?? '').isNotEmpty) row['notes'],
                      'إجمالي المشتريات: ${((row['totalPurchases'] as num?) ?? 0).toStringAsFixed(3)} د.ك',
                    ].whereType<String>().join(' · '),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _deleteSupplier(row),
                  ),
                ),
              ),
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
              final lineCount = (row['lines'] as List?)?.length ?? 0;
              return Card(
                child: ListTile(
                  title: Text(
                    '${row['vendorName'] ?? 'مورد'} — ${total.toStringAsFixed(3)} د.ك',
                  ),
                  subtitle: Text(
                    '${row['purchaseDate'] ?? row['createdAt'] ?? ''} · $lineCount بند · '
                    '${closed ? 'معتمدة' : 'مسودة'}',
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
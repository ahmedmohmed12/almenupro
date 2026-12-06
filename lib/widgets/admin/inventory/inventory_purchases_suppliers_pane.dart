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

  Future<Map<String, dynamic>?> _showSupplierForm({
    Map<String, dynamic>? existing,
  }) async {
    final editing = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(editing ? 'تعديل المورد' : 'إضافة مورد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم المورد *'),
                textDirection: TextDirection.rtl,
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
                textDirection: TextDirection.rtl,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
            child: Text(editing ? 'حفظ التعديل' : 'حفظ المورد'),
          ),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return null;
    final body = {
      'name': nameCtrl.text.trim(),
      'phone': phoneCtrl.text.trim(),
      'notes': notesCtrl.text.trim(),
    };
    try {
      if (editing) {
        return await InventoryApiService.instance.patchSupplier(
          '${existing!['id']}',
          body,
          restaurantId: widget.restaurantId,
        );
      }
      return await InventoryApiService.instance.createSupplier(
        body,
        restaurantId: widget.restaurantId,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
      }
      return null;
    }
  }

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

    var suppliersInDialog = List<Map<String, dynamic>>.from(_suppliers);
    String? supplierId =
        suppliersInDialog.isNotEmpty ? suppliersInDialog.first['id']?.toString() : null;
    var purchaseDate = DateTime.now();
    final lines = seedLines ?? [_PurchaseLineDraft()];
    final noteCtrl = TextEditingController();
    final paidCtrl = TextEditingController();
    /// `full` = مدفوعة بالكامل؛ `deferred` = آجل / دفعة جزئية (يُرسَل partial أو credit للـ API).
    var paymentStatus = 'full';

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
                    if (suppliersInDialog.isEmpty)
                      const Text(
                        'لا يوجد موردون. أضف مورداً سريعاً ثم أكمل الفاتورة.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      )
                    else
                      DropdownButtonFormField<String>(
                        value: supplierId,
                        decoration: const InputDecoration(labelText: 'المورد'),
                        items: suppliersInDialog
                            .map(
                              (s) => DropdownMenuItem(
                                value: s['id']?.toString(),
                                child: Text(s['name']?.toString() ?? ''),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setLocal(() => supplierId = v),
                      ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final created = await _showSupplierForm();
                        if (created == null) return;
                        await _reload();
                        if (!ctx.mounted) return;
                        suppliersInDialog = List<Map<String, dynamic>>.from(_suppliers);
                        setLocal(() {
                          supplierId = created['id']?.toString() ??
                              suppliersInDialog.last['id']?.toString();
                        });
                      },
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: const Text('إضافة مورد سريع'),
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
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: paymentStatus,
                      decoration: const InputDecoration(labelText: 'حالة الدفع'),
                      items: const [
                        DropdownMenuItem(value: 'full', child: Text('مدفوعة بالكامل')),
                        DropdownMenuItem(
                          value: 'deferred',
                          child: Text('آجل / دفعة جزئية'),
                        ),
                      ],
                      onChanged: (v) => setLocal(() => paymentStatus = v ?? 'full'),
                    ),
                    if (paymentStatus == 'full') ...[
                      Text(
                        'المدفوع: ${invoiceTotal.toStringAsFixed(3)} د.ك — المتبقي من الفاتورة: 0.000 د.ك',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                      ),
                    ],
                    if (paymentStatus == 'deferred') ...[
                      TextField(
                        controller: paidCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                        ],
                        decoration: InputDecoration(
                          labelText: 'المبلغ المدفوع الآن (د.ك)',
                          hintText: '0 أو أقل من ${invoiceTotal.toStringAsFixed(3)}',
                        ),
                        onChanged: (_) => setLocal(() {}),
                      ),
                      Text(
                        'المتبقي من الفاتورة: ${(invoiceTotal - (double.tryParse(paidCtrl.text.replaceAll(',', '.')) ?? 0).clamp(0, invoiceTotal)).toStringAsFixed(3)} د.ك',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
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
                onPressed: supplierId != null && suppliersInDialog.isNotEmpty
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: const Text('حفظ واعتماد'),
              ),
            ],
          );
        },
      ),
    );
    if (saved != true || supplierId == null) return;

    final supplier = _suppliers.firstWhere(
      (s) => s['id']?.toString() == supplierId,
      orElse: () => const {},
    );
    if (supplier.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر مورداً صالحاً للفاتورة')),
      );
      return;
    }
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
      double invoiceTotal = 0;
      for (final row in apiLines) {
        invoiceTotal +=
            (row['qtyInPurchaseUom'] as num).toDouble() *
            (row['unitCostInPurchaseUom'] as num).toDouble();
      }
      final String paymentMode;
      double? amountPaid;
      if (paymentStatus == 'full') {
        paymentMode = 'full';
      } else {
        final parsedPaid = paidCtrl.text.trim().isEmpty
            ? 0.0
            : double.tryParse(paidCtrl.text.replaceAll(',', '.'));
        if (parsedPaid == null || parsedPaid < 0) {
          throw Exception('أدخل مبلغاً مدفوعاً صالحاً (0 أو أقل من الإجمالي)');
        }
        if (parsedPaid > invoiceTotal + 0.0005) {
          throw Exception('المبلغ المدفوع لا يمكن أن يتجاوز إجمالي الفاتورة');
        }
        amountPaid = parsedPaid;
        paymentMode = parsedPaid > 0.0005 ? 'partial' : 'credit';
      }
      final created = await InventoryApiService.instance.createPurchase(
        {
          'supplierId': supplierId,
          'vendorName': supplier['name'],
          'purchaseDate': dateStr,
          'notes': noteCtrl.text.trim(),
          'paymentMode': paymentMode,
          if (paymentStatus == 'deferred') 'amountPaid': amountPaid ?? 0,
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
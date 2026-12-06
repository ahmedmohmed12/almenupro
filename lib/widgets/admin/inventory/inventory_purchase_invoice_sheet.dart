import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/inventory_api_service.dart';
import '../../inventory/purchase_line_uom_fields.dart';
import 'inventory_theme.dart';

class InventoryPurchaseLineSeed {
  const InventoryPurchaseLineSeed({
    this.itemId,
    this.qty = '1',
    this.cost = '0',
    this.purchaseUnitId,
  });

  final String? itemId;
  final String qty;
  final String cost;
  final String? purchaseUnitId;
}

enum InventoryPurchaseSaveMode {
  draftOnly,
  draftAndApprove,
}

/// Bottom-sheet purchase invoice — same layout as الحركات اليومية, with supplier + payment.
Future<bool> showInventoryPurchaseInvoiceSheet({
  required BuildContext context,
  required String restaurantId,
  required List<Map<String, dynamic>> stockItems,
  required List<Map<String, dynamic>> suppliers,
  required Future<List<Map<String, dynamic>>> Function() reloadSuppliers,
  required Future<void> Function() onSuccess,
  InventoryPurchaseSaveMode saveMode = InventoryPurchaseSaveMode.draftOnly,
  Map<String, dynamic>? existing,
  List<InventoryPurchaseLineSeed>? seedLines,
}) async {
  final editing = existing != null;
  final docId = existing?['id']?.toString();
  final invoiceCtrl = TextEditingController(text: existing?['invoiceRef']?.toString() ?? '');
  final taxCtrl = TextEditingController(text: '${existing?['taxAmount'] ?? '0'}');
  final notesCtrl = TextEditingController(text: existing?['notes']?.toString() ?? '');
  final paidCtrl = TextEditingController();
  var purchaseDate = DateTime.tryParse(existing?['purchaseDate']?.toString() ?? '') ?? DateTime.now();
  var suppliersLocal = List<Map<String, dynamic>>.from(suppliers);
  String? supplierId = existing?['supplierId']?.toString();
  if (supplierId == null || supplierId.isEmpty) {
    final vendor = existing?['vendorName']?.toString() ?? '';
    for (final s in suppliersLocal) {
      if (s['name']?.toString() == vendor) {
        supplierId = s['id']?.toString();
        break;
      }
    }
  }
  supplierId ??= suppliersLocal.isNotEmpty ? suppliersLocal.first['id']?.toString() : null;

  var paymentStatus = 'full';
  if (!editing) {
    final mode = existing?['paymentMode']?.toString() ?? '';
    // only for re-open flows; new invoices default full
    if (mode == 'credit' || mode == 'partial') paymentStatus = 'deferred';
  }

  final lines = <_LineState>[];
  void seedFromExisting() {
    final rawLines = existing?['lines'];
    if (rawLines is List && rawLines.isNotEmpty) {
      for (final row in rawLines) {
        if (row is! Map) continue;
        final line = _LineState();
        line.itemId = row['itemId']?.toString();
        line.qtyController.text = '${row['qtyInPurchaseUom'] ?? row['qty'] ?? '1'}';
        line.costController.text = '${row['unitCostInPurchaseUom'] ?? row['unitCost'] ?? '0'}';
        line.purchaseUnitId = row['purchaseUnitId']?.toString();
        lines.add(line);
      }
    }
  }

  if (seedLines != null && seedLines.isNotEmpty) {
    for (final seed in seedLines) {
      final line = _LineState();
      line.itemId = seed.itemId;
      line.qtyController.text = seed.qty;
      line.costController.text = seed.cost;
      line.purchaseUnitId = seed.purchaseUnitId;
      lines.add(line);
    }
  } else {
    seedFromExisting();
  }
  if (lines.isEmpty) {
    final line = _LineState();
    if (stockItems.isNotEmpty) {
      line.itemId = stockItems.first['id']?.toString();
    }
    lines.add(line);
  }

  Map<String, dynamic>? itemById(String? id) {
    if (id == null) return null;
    for (final row in stockItems) {
      if (row['id']?.toString() == id) return row;
    }
    return null;
  }

  final saveLabel = editing
      ? 'حفظ التعديل'
      : saveMode == InventoryPurchaseSaveMode.draftAndApprove
          ? 'حفظ واعتماد'
          : 'حفظ مسودة';

  final title = editing
      ? 'تعديل مسودة شراء'
      : saveMode == InventoryPurchaseSaveMode.draftAndApprove
          ? 'فاتورة شراء جديدة'
          : 'مشتريات — عدة بنود (مسودة)';

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        for (final line in lines) {
          line.attachRebuild(setLocal);
        }
        double invoiceTotal = 0;
        for (final line in lines) {
          final qty = double.tryParse(line.qtyController.text.replaceAll(',', '.')) ?? 0;
          final cost = double.tryParse(line.costController.text.replaceAll(',', '.')) ?? 0;
          invoiceTotal += qty * cost;
        }
        final tax = double.tryParse(taxCtrl.text.replaceAll(',', '.')) ?? 0;
        final totalWithTax = invoiceTotal + tax;

        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.88,
            maxChildSize: 0.96,
            builder: (_, scroll) => SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  const SizedBox(height: 12),
                  if (suppliersLocal.isEmpty)
                    const Text(
                      'لا يوجد موردون. أضف مورداً جديداً ثم أكمل الفاتورة.',
                      style: TextStyle(color: Color(0xFF64748B)),
                    )
                  else
                    DropdownButtonFormField<String>(
                      value: supplierId,
                      decoration: const InputDecoration(
                        labelText: 'المورد',
                        border: OutlineInputBorder(),
                      ),
                      items: suppliersLocal
                          .map(
                            (s) => DropdownMenuItem(
                              value: s['id']?.toString(),
                              child: Text(s['name']?.toString() ?? ''),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setLocal(() => supplierId = v),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final created = await showInventorySupplierFormDialog(
                        context: ctx,
                        restaurantId: restaurantId,
                      );
                      if (created == null) return;
                      suppliersLocal = await reloadSuppliers();
                      if (!ctx.mounted) return;
                      setLocal(() {
                        supplierId = created['id']?.toString();
                      });
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('+ مورد جديد'),
                  ),
                  const SizedBox(height: 8),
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
                  TextField(
                    controller: invoiceCtrl,
                    decoration: const InputDecoration(
                      labelText: 'رقم الفاتورة',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: taxCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'الضريبة (د.ك)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 8),
                  ..._lineEditors(lines, stockItems, itemById, setLocal),
                  TextButton.icon(
                    onPressed: () => setLocal(() {
                      final line = _LineState();
                      if (stockItems.isNotEmpty) {
                        line.itemId = stockItems.first['id']?.toString();
                      }
                      lines.add(line);
                    }),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة بند شراء'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'إجمالي الفاتورة: ${totalWithTax.toStringAsFixed(3)} د.ك',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  if (!editing) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: paymentStatus,
                      decoration: const InputDecoration(
                        labelText: 'حالة الفاتورة',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'full', child: Text('مدفوعة بالكامل')),
                        DropdownMenuItem(
                          value: 'deferred',
                          child: Text('آجل / دفعة جزئية'),
                        ),
                      ],
                      onChanged: (v) => setLocal(() => paymentStatus = v ?? 'full'),
                    ),
                    const SizedBox(height: 8),
                    if (paymentStatus == 'full')
                      Text(
                        'المدفوع: ${totalWithTax.toStringAsFixed(3)} د.ك — المتبقي: 0.000 د.ك',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                      )
                    else ...[
                      TextField(
                        controller: paidCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                        ],
                        decoration: InputDecoration(
                          labelText: 'المبلغ المدفوع الآن (د.ك)',
                          hintText: '0 أو أقل من ${totalWithTax.toStringAsFixed(3)}',
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (_) => setLocal(() {}),
                      ),
                      Text(
                        'المتبقي: ${(totalWithTax - (double.tryParse(paidCtrl.text.replaceAll(',', '.')) ?? 0).clamp(0, totalWithTax)).toStringAsFixed(3)} د.ك',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
                    onPressed: suppliersLocal.isEmpty || supplierId == null
                        ? null
                        : () async {
                            try {
                              final supplier = suppliersLocal.firstWhere(
                                (s) => s['id']?.toString() == supplierId,
                              );
                              final bodyLines = <Map<String, dynamic>>[];
                              for (final line in lines) {
                                if (line.itemId == null) continue;
                                final qty = double.tryParse(
                                      line.qtyController.text.replaceAll(',', '.'),
                                    ) ??
                                    0;
                                if (qty <= 0) continue;
                                bodyLines.add({
                                  'itemId': line.itemId,
                                  'qtyInPurchaseUom': qty,
                                  'unitCostInPurchaseUom':
                                      double.tryParse(line.costController.text.replaceAll(',', '.')) ??
                                          0,
                                  if (line.purchaseUnitId != null &&
                                      line.purchaseUnitId!.isNotEmpty)
                                    'purchaseUnitId': line.purchaseUnitId,
                                });
                              }
                              if (bodyLines.isEmpty) {
                                throw Exception('أضف بنداً واحداً على الأقل بكمية صحيحة');
                              }
                              final dateStr =
                                  '${purchaseDate.year}-${purchaseDate.month.toString().padLeft(2, '0')}-${purchaseDate.day.toString().padLeft(2, '0')}';
                              final payload = <String, dynamic>{
                                'supplierId': supplierId,
                                'vendorName': supplier['name'],
                                'invoiceRef': invoiceCtrl.text.trim(),
                                'notes': notesCtrl.text.trim(),
                                'purchaseDate': dateStr,
                                'lines': bodyLines,
                                'taxAmount': tax,
                              };
                              if (!editing) {
                                final pay = _resolvePayment(
                                  paymentStatus: paymentStatus,
                                  paidCtrl: paidCtrl,
                                  totalWithTax: totalWithTax,
                                );
                                payload['paymentMode'] = pay.mode;
                                if (paymentStatus == 'deferred') {
                                  payload['amountPaid'] = pay.amountPaid;
                                }
                              }
                              Map<String, dynamic> saved;
                              if (editing && docId != null) {
                                saved = await InventoryApiService.instance.patchPurchase(
                                  docId,
                                  payload,
                                  restaurantId: restaurantId,
                                );
                              } else {
                                saved = await InventoryApiService.instance.createPurchase(
                                  payload,
                                  restaurantId: restaurantId,
                                );
                              }
                              final purchaseId = saved['id']?.toString();
                              if (saveMode == InventoryPurchaseSaveMode.draftAndApprove &&
                                  purchaseId != null &&
                                  purchaseId.isNotEmpty) {
                                await InventoryApiService.instance.closePurchase(
                                  purchaseId,
                                  restaurantId: restaurantId,
                                );
                              }
                              if (ctx.mounted) Navigator.pop(ctx, true);
                              await onSuccess();
                            } catch (error) {
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      error.toString().replaceFirst('Exception: ', ''),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                    child: Text(saveLabel),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  return ok == true;
}

class _PaymentResolved {
  _PaymentResolved({required this.mode, required this.amountPaid});
  final String mode;
  final double amountPaid;
}

_PaymentResolved _resolvePayment({
  required String paymentStatus,
  required TextEditingController paidCtrl,
  required double totalWithTax,
}) {
  if (paymentStatus == 'full') {
    return _PaymentResolved(mode: 'full', amountPaid: totalWithTax);
  }
  final parsedPaid = paidCtrl.text.trim().isEmpty
      ? 0.0
      : double.tryParse(paidCtrl.text.replaceAll(',', '.'));
  if (parsedPaid == null || parsedPaid < 0) {
    throw Exception('أدخل مبلغاً مدفوعاً صالحاً (0 أو أقل من الإجمالي)');
  }
  if (parsedPaid > totalWithTax + 0.0005) {
    throw Exception('المبلغ المدفوع لا يمكن أن يتجاوز إجمالي الفاتورة');
  }
  final mode = parsedPaid > 0.0005 ? 'partial' : 'credit';
  return _PaymentResolved(mode: mode, amountPaid: parsedPaid);
}

class _LineState {
  _LineState()
      : qtyController = TextEditingController(text: '1'),
        costController = TextEditingController(text: '0');
  String? itemId;
  String? purchaseUnitId;
  final TextEditingController qtyController;
  final TextEditingController costController;
  var _rebuildAttached = false;

  void attachRebuild(void Function(void Function()) setLocal) {
    if (_rebuildAttached) return;
    _rebuildAttached = true;
    qtyController.addListener(() => setLocal(() {}));
    costController.addListener(() => setLocal(() {}));
  }
}

List<Widget> _lineEditors(
  List<_LineState> lines,
  List<Map<String, dynamic>> stockItems,
  Map<String, dynamic>? Function(String?) itemById,
  void Function(void Function()) setLocal,
) {
  return List.generate(lines.length, (i) {
    final line = lines[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              value: line.itemId,
              decoration: const InputDecoration(labelText: 'صنف مخزون', border: OutlineInputBorder()),
              items: stockItems
                  .map(
                    (row) => DropdownMenuItem(
                      value: row['id']?.toString(),
                      child: Text(row['name']?.toString() ?? ''),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setLocal(() {
                line.itemId = v;
                line.purchaseUnitId = null;
              }),
            ),
            PurchaseLineUomFields(
              item: itemById(line.itemId),
              qtyController: line.qtyController,
              costController: line.costController,
              purchaseUnitId: line.purchaseUnitId,
              onPurchaseUnitChanged: (v) => line.purchaseUnitId = v,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                onPressed: lines.length <= 1
                    ? null
                    : () => setLocal(() {
                          lines[i].qtyController.dispose();
                          lines[i].costController.dispose();
                          lines.removeAt(i);
                        }),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );
  });
}

Future<Map<String, dynamic>?> showInventorySupplierFormDialog({
  required BuildContext context,
  required String restaurantId,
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
        restaurantId: restaurantId,
      );
    }
    return await InventoryApiService.instance.createSupplier(body, restaurantId: restaurantId);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
    return null;
  }
}
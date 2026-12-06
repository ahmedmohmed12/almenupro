import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/central_kitchen.dart';
import '../../../services/api_service.dart';
import '../../../utils/inventory_uom.dart';
import '../../inventory/purchase_line_uom_fields.dart';
import '../inventory/inventory_theme.dart';

const _ckUomChoices = [
  ('g', 'غرام (g)'),
  ('kg', 'كيلو (kg)'),
  ('ml', 'مل (ml)'),
  ('l', 'لتر (l)'),
  ('piece', 'حبة'),
  ('bunch', 'ربطة'),
  ('portion', 'حصة'),
  ('unit', 'وحدة'),
];

/// وحدات سريعة عند الإضافة: تُوحّد التخزين والوصفة (معامل 1).
const _ckPrimaryUomChoices = [
  ('g', 'جرام (جم)'),
  ('kg', 'كيلو (كجم)'),
  ('l', 'لتر'),
  ('unit', 'وحدة (حبة/قطعة)'),
];

void _applyPrimaryUom(String code, void Function(void Function()) setState, {
  required void Function(String) setRecipe,
  required void Function(String) setStorage,
  required void Function(double) setFactor,
}) {
  setState(() {
    setStorage(code);
    setRecipe(code == 'unit' ? 'unit' : code);
    setFactor(1);
  });
}

String _formatMin(double? value) {
  if (value == null || value <= 0) return '';
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toStringAsFixed(3);
}

double? _parseMin(String raw) {
  final trimmed = raw.trim().replaceAll(',', '.');
  if (trimmed.isEmpty) return null;
  final parsed = double.tryParse(trimmed);
  if (parsed == null || parsed < 0) return null;
  return parsed;
}

Widget _conversionPreview({
  required String storageUom,
  required String recipeUom,
  required double factor,
}) {
  if (factor <= 0) return const SizedBox.shrink();
  final storageLabel = InventoryUom.labelAr(storageUom);
  final recipeLabel = InventoryUom.labelAr(recipeUom);
  final exampleStorage = factor >= 1 ? 1.0 : factor;
  final exampleRecipe = exampleStorage * factor;
  return Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFE8F5E9),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      'مثال حي: $exampleStorage $storageLabel = ${exampleRecipe.toStringAsFixed(exampleRecipe == exampleRecipe.roundToDouble() ? 0 : 2)} $recipeLabel '
      '(معامل ${factor == factor.roundToDouble() ? factor.toStringAsFixed(0) : factor.toStringAsFixed(3)})',
      style: const TextStyle(fontSize: 12),
    ),
  );
}

class CentralKitchenPurchaseLineSeed {
  const CentralKitchenPurchaseLineSeed({
    this.rawMaterialId,
    this.qty = '1',
    this.cost = '0',
  });

  final String? rawMaterialId;
  final String qty;
  final String cost;
}

Future<bool> showCentralKitchenRawMaterialDialog({
  required BuildContext context,
  required String restaurantId,
  CentralKitchenRawMaterial? existing,
  required ValueChanged<CentralKitchenState> onState,
}) async {
  final editing = existing != null;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final categoryCtrl = TextEditingController(text: existing?.category ?? 'خام');
  const itemType = 'RAW';
  final qtyCtrl = TextEditingController(
    text: existing != null ? existing.currentQty.toString() : '0',
  );
  final costCtrl = TextEditingController(
    text: existing != null && existing.unitCost > 0
        ? existing.unitCost.toStringAsFixed(3)
        : '',
  );
  final minCtrl = TextEditingController(text: _formatMin(existing?.minStock));
  var recipeUom = existing?.recipeUom ?? 'kg';
  var storageUom = existing?.storageUom ?? 'kg';
  var factor = existing?.storageToRecipeFactor ?? 1.0;
  var primaryUom = existing != null &&
          existing.storageUom == existing.recipeUom &&
          _ckPrimaryUomChoices.any((e) => e.$1 == existing.storageUom)
      ? existing.storageUom
      : (existing?.storageUom ?? 'kg');
  String? unitPresetId = existing?.unitPresetId;
  var purchasingUnits = existing != null
      ? List<Map<String, dynamic>>.from(existing.purchasingUnits)
      : <Map<String, dynamic>>[];

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        return AlertDialog(
          title: Text(editing ? 'تعديل مادة خام' : 'إضافة مادة خام (RAW)'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: categoryCtrl,
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      labelText: 'التصنيف',
                      border: OutlineInputBorder(),
                      helperText: 'مثل: خام، مواد جافة، ألبان، تغليف',
                    ),
                  ),
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'النوع',
                      border: OutlineInputBorder(),
                    ),
                    child: Text(itemType, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _ckPrimaryUomChoices.any((e) => e.$1 == primaryUom)
                        ? primaryUom
                        : 'kg',
                    decoration: const InputDecoration(
                      labelText: 'وحدة القياس *',
                      border: OutlineInputBorder(),
                      helperText: 'جرام · كيلو · لتر · وحدة — تُستخدم في المخزن والوصفة',
                    ),
                    items: _ckPrimaryUomChoices
                        .map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2)))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      _applyPrimaryUom(
                        v,
                        setDialogState,
                        setRecipe: (c) => recipeUom = c,
                        setStorage: (c) {
                          storageUom = c;
                          primaryUom = c;
                        },
                        setFactor: (f) => factor = f,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'الرصيد / الكمية',
                      border: const OutlineInputBorder(),
                      helperText: 'بوحدة ${InventoryUom.labelAr(storageUom)}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: costCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'تكلفة الوحدة (د.ك)',
                      border: const OutlineInputBorder(),
                      helperText:
                          'يُحدَّث بمتوسط التكلفة المرجح (AVCO) عند المشتريات — اختياري عند الإضافة',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    value: kInventoryUnitPresets.containsKey(unitPresetId) ? unitPresetId : null,
                    decoration: const InputDecoration(
                      labelText: 'قالب وحدات سريع (Foodics)',
                      border: OutlineInputBorder(),
                      helperText: 'وحدة التخزين = أساس الجرد والشراء',
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('بدون قالب — يدوي')),
                      ...kInventoryUnitPresets.entries.map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value['labelAr'] as String),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDialogState(() {
                      unitPresetId = v;
                      if (v != null && kInventoryUnitPresets.containsKey(v)) {
                        final preset = kInventoryUnitPresets[v]!;
                        recipeUom = preset['recipeUom'] as String;
                        storageUom = preset['storageUom'] as String;
                        factor = (preset['storageToRecipeFactor'] as num).toDouble();
                        purchasingUnits = (preset['purchasingUnits'] as List)
                            .map((u) => Map<String, dynamic>.from(u as Map))
                            .toList();
                      }
                    }),
                  ),
                  if (purchasingUnits.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'وحدات الشراء → أساس ${InventoryUom.labelAr(storageUom)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    ...purchasingUnits.map(
                      (u) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '• ${u['name']} = ${u['factorToStorage']} ${InventoryUom.labelAr(storageUom)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _ckUomChoices.any((e) => e.$1 == recipeUom) ? recipeUom : 'g',
                    decoration: const InputDecoration(
                      labelText: 'وحدة الوصفة الأساس',
                      border: OutlineInputBorder(),
                    ),
                    items: _ckUomChoices
                        .map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => recipeUom = v ?? recipeUom),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _ckUomChoices.any((e) => e.$1 == storageUom) ? storageUom : 'kg',
                    decoration: const InputDecoration(
                      labelText: 'وحدة التخزين (= أساس الجرد والمشتريات)',
                      border: OutlineInputBorder(),
                    ),
                    items: _ckUomChoices
                        .map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => storageUom = v ?? storageUom),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: factor.toString(),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'معامل التخزين → الوصفة',
                      border: OutlineInputBorder(),
                      helperText: 'مثال: 1 كغ = 1000 غ → المعامل 1000',
                    ),
                    onChanged: (v) => setDialogState(() => factor = double.tryParse(v) ?? factor),
                  ),
                  const SizedBox(height: 8),
                  _conversionPreview(
                    storageUom: storageUom,
                    recipeUom: recipeUom,
                    factor: factor,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: minCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'الحد الأدنى للتنبيه',
                      border: const OutlineInputBorder(),
                      helperText:
                          'بوحدة ${InventoryUom.labelAr(storageUom)} — يظهر في النواقص والمشتريات',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              child: Text(editing ? 'حفظ التعديل' : 'حفظ'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true || nameCtrl.text.trim().isEmpty) return false;
  try {
    final initialCost = costCtrl.text.trim().isEmpty
        ? (existing?.unitCost ?? 0)
        : (double.tryParse(costCtrl.text.replaceAll(',', '.')) ?? 0);
    final next = await ApiService.instance.saveCentralKitchenRawMaterial(
      restaurantId: restaurantId,
      id: existing?.id,
      name: nameCtrl.text.trim(),
      unit: storageUom,
      storageUom: storageUom,
      recipeUom: recipeUom,
      category: categoryCtrl.text.trim().isEmpty ? 'خام' : categoryCtrl.text.trim(),
      itemType: itemType,
      storageToRecipeFactor: factor,
      purchasingUnits: purchasingUnits,
      unitPresetId: unitPresetId,
      currentQty: double.tryParse(qtyCtrl.text.replaceAll(',', '.')) ?? 0,
      unitCost: initialCost,
      minStock: _parseMin(minCtrl.text) ?? 0,
    );
    onState(next);
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
    return false;
  }
}

Future<CentralKitchenSupplier?> showCentralKitchenSupplierFormDialog({
  required BuildContext context,
  required String restaurantId,
  CentralKitchenSupplier? existing,
  ValueChanged<CentralKitchenState>? onState,
}) async {
  final editing = existing != null;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');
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
            if (editing && existing.remaining > 0.0005)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'المتبقي الحالي: ${existing.remaining.toStringAsFixed(3)} د.ك · '
                  'مشتريات ${existing.purchases.toStringAsFixed(3)} · مدفوع ${existing.paid.toStringAsFixed(3)}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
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
  try {
    final next = await ApiService.instance.saveCentralKitchenSupplier(
      restaurantId: restaurantId,
      id: existing?.id,
      name: nameCtrl.text.trim(),
      phone: phoneCtrl.text.trim(),
      notes: notesCtrl.text.trim(),
    );
    onState?.call(next);
    final targetName = nameCtrl.text.trim();
    if (editing) {
      return next.suppliers.cast<CentralKitchenSupplier?>().firstWhere(
            (s) => s!.id == existing!.id,
            orElse: () => existing,
          )!;
    }
    return next.suppliers.reversed.firstWhere(
      (s) => s.name == targetName,
      orElse: () => next.suppliers.last,
    );
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
    return null;
  }
}

Future<bool> showCentralKitchenPurchaseInvoiceSheet({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenState state,
  required ValueChanged<CentralKitchenState> onState,
  List<CentralKitchenPurchaseLineSeed>? seedLines,
}) async {
  var suppliersLocal = List<CentralKitchenSupplier>.from(state.suppliers);
  var materialsLocal = List<CentralKitchenRawMaterial>.from(state.rawMaterials);
  if (materialsLocal.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('لا توجد مواد خام لإضافتها للفاتورة')),
    );
    return false;
  }

  final invoiceCtrl = TextEditingController();
  final taxCtrl = TextEditingController(text: '0');
  final notesCtrl = TextEditingController();
  final paidCtrl = TextEditingController();
  var purchaseDate = DateTime.now();
  String? supplierId = suppliersLocal.isNotEmpty ? suppliersLocal.first.id : null;
  var paymentStatus = 'full';

  final lines = <_CkLineState>[];
  if (seedLines != null && seedLines.isNotEmpty) {
    for (final seed in seedLines) {
      final line = _CkLineState();
      line.rawId = seed.rawMaterialId;
      line.qtyController.text = seed.qty;
      line.costController.text = seed.cost;
      lines.add(line);
    }
  }
  if (lines.isEmpty) {
    final line = _CkLineState();
    line.rawId = materialsLocal.first.id;
    lines.add(line);
  }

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
                  const Text(
                    'فاتورة شراء جديدة',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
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
                          .map((s) => DropdownMenuItem(value: s.id, child: Text(s.name)))
                          .toList(),
                      onChanged: (v) => setLocal(() => supplierId = v),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final created = await showCentralKitchenSupplierFormDialog(
                        context: ctx,
                        restaurantId: restaurantId,
                        onState: (next) {
                          suppliersLocal = next.suppliers;
                          materialsLocal = next.rawMaterials;
                          onState(next);
                        },
                      );
                      if (created == null || !ctx.mounted) return;
                      setLocal(() => supplierId = created.id);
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
                  ..._ckLineEditors(lines, materialsLocal, setLocal),
                  TextButton.icon(
                    onPressed: () => setLocal(() {
                      final line = _CkLineState();
                      line.rawId = materialsLocal.first.id;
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
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: paymentStatus,
                    decoration: const InputDecoration(
                      labelText: 'حالة الفاتورة',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'full', child: Text('مدفوعة بالكامل')),
                      DropdownMenuItem(value: 'deferred', child: Text('آجل / دفعة جزئية')),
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
                              final bodyLines = <Map<String, dynamic>>[];
                              for (final line in lines) {
                                if (line.rawId == null) continue;
                                final qty = double.tryParse(
                                      line.qtyController.text.replaceAll(',', '.'),
                                    ) ??
                                    0;
                                if (qty <= 0) continue;
                                bodyLines.add({
                                  'rawMaterialId': line.rawId,
                                  'qty': qty,
                                  'unitCost': double.tryParse(
                                        line.costController.text.replaceAll(',', '.'),
                                      ) ??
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
                              final pay = _resolveCkPayment(
                                paymentStatus: paymentStatus,
                                paidCtrl: paidCtrl,
                                totalWithTax: totalWithTax,
                              );
                              final payload = <String, dynamic>{
                                'supplierId': supplierId,
                                'lines': bodyLines,
                                'taxAmount': tax,
                                'purchaseDate': dateStr,
                                'notes': [
                                  if (invoiceCtrl.text.trim().isNotEmpty)
                                    'فاتورة: ${invoiceCtrl.text.trim()}',
                                  notesCtrl.text.trim(),
                                ].where((s) => s.isNotEmpty).join(' · '),
                                'paymentMode': pay.mode,
                              };
                              if (paymentStatus == 'deferred') {
                                payload['amountPaid'] = pay.amountPaid;
                              }
                              final next = await ApiService.instance.createCentralKitchenPurchase(
                                restaurantId: restaurantId,
                                body: payload,
                              );
                              if (ctx.mounted) Navigator.pop(ctx, true);
                              onState(next);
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
                    child: const Text('حفظ واعتماد'),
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

class _CkPaymentResolved {
  _CkPaymentResolved({required this.mode, required this.amountPaid});
  final String mode;
  final double amountPaid;
}

_CkPaymentResolved _resolveCkPayment({
  required String paymentStatus,
  required TextEditingController paidCtrl,
  required double totalWithTax,
}) {
  if (paymentStatus == 'full') {
    return _CkPaymentResolved(mode: 'full', amountPaid: totalWithTax);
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
  return _CkPaymentResolved(mode: mode, amountPaid: parsedPaid);
}

class _CkLineState {
  _CkLineState()
      : qtyController = TextEditingController(text: '1'),
        costController = TextEditingController(text: '0');
  String? rawId;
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

List<Widget> _ckLineEditors(
  List<_CkLineState> lines,
  List<CentralKitchenRawMaterial> materials,
  void Function(void Function()) setLocal,
) {
  CentralKitchenRawMaterial? rawById(String? id) {
    if (id == null) return null;
    for (final r in materials) {
      if (r.id == id) return r;
    }
    return null;
  }

  return List.generate(lines.length, (i) {
    final line = lines[i];
    final item = rawById(line.rawId)?.toInventoryItemMap();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              value: line.rawId,
              decoration: const InputDecoration(
                labelText: 'مادة خام',
                border: OutlineInputBorder(),
              ),
              items: materials
                  .map((r) => DropdownMenuItem(value: r.id, child: Text(r.name)))
                  .toList(),
              onChanged: (v) => setLocal(() {
                line.rawId = v;
                line.purchaseUnitId = null;
              }),
            ),
            PurchaseLineUomFields(
              item: item,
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

Future<void> showCentralKitchenSupplierPaymentDialog({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenSupplier supplier,
  required ValueChanged<CentralKitchenState> onState,
}) async {
  final remaining = supplier.remaining;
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
        final valid =
            fullSettlement || (parsed != null && parsed > 0 && parsed <= remaining + 0.0005);
        return AlertDialog(
          title: Text('سداد للمورد: ${supplier.name}'),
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
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              child: Text(fullSettlement ? 'تسوية كاملة' : 'تسجيل الدفعة'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  final pay = fullSettlement
      ? remaining
      : double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0;
  if (pay <= 0) return;
  try {
    onState(await ApiService.instance.payCentralKitchenSupplier(
      restaurantId: restaurantId,
      supplierId: supplier.id,
      amount: pay,
      note: noteCtrl.text.trim().isNotEmpty
          ? noteCtrl.text.trim()
          : (fullSettlement ? 'تسوية كاملة' : ''),
    ));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث سداد المورد')),
      );
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }
}
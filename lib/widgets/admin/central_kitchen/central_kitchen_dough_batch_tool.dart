import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/central_kitchen.dart';
import '../../../services/api_service.dart';
import '../../../utils/inventory_uom.dart';
import '../inventory/inventory_theme.dart';
import 'central_kitchen_selling_price_advisor.dart';

class _IngDraft {
  _IngDraft({this.rawId})
      : qty = TextEditingController(text: '0');
  String? rawId;
  final TextEditingController qty;
}

class _AllocDraft {
  _AllocDraft({this.productId})
      : qty = TextEditingController(text: '0');
  String? productId;
  final TextEditingController qty;
}

Future<void> showCentralKitchenDoughBatchTool({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenState state,
  required ValueChanged<CentralKitchenState> onState,
  CentralKitchenDoughBatch? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? 'عجنة');
  final yieldCtrl = TextEditingController(
    text: existing != null ? existing.totalYieldQty.toString() : '1000',
  );
  final raws = state.rawMaterials;
  final products = state.products;

  final ingredients = existing != null && existing.lines.isNotEmpty
      ? existing.lines
          .map(
            (l) => _IngDraft(rawId: l.rawMaterialId)
              ..qty.text = l.qty.toString(),
          )
          .toList()
      : <_IngDraft>[_IngDraft(rawId: raws.isNotEmpty ? raws.first.id : null)];

  final allocations = existing != null && existing.allocations.isNotEmpty
      ? existing.allocations
          .map(
            (a) => _AllocDraft(productId: a.productId)
              ..qty.text = a.qtyPerUnit.toString(),
          )
          .toList()
      : <_AllocDraft>[
          if (products.isNotEmpty) _AllocDraft(productId: products.first.id)..qty.text = '0',
        ];

  String? savedBatchId = existing?.id;

  double previewCost(List<_IngDraft> ings) {
    var total = 0.0;
    for (final line in ings) {
      final raw = raws.cast<CentralKitchenRawMaterial?>().firstWhere(
            (r) => r?.id == line.rawId,
            orElse: () => null,
          );
      if (raw == null) continue;
      final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
      total += q * raw.unitCostPerRecipeUom;
    }
    return total;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final totalCost = previewCost(ingredients);
        final yieldQty = double.tryParse(yieldCtrl.text.replaceAll(',', '.')) ?? 0;
        final costPerG = yieldQty > 0 ? totalCost / yieldQty : 0;

        return AlertDialog(
          title: const Text('تجميع العجنة وتوزيعها على المنتجات'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الدفعة',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('مواد الخام', style: TextStyle(fontWeight: FontWeight.w800)),
                  ...ingredients.asMap().entries.map((e) {
                    final line = e.value;
                    final raw = raws.cast<CentralKitchenRawMaterial?>().firstWhere(
                          (r) => r?.id == line.rawId,
                          orElse: () => null,
                        );
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              value: line.rawId,
                              decoration: const InputDecoration(
                                labelText: 'مادة',
                                border: OutlineInputBorder(),
                              ),
                              items: raws
                                  .map((r) => DropdownMenuItem(value: r.id, child: Text(r.name)))
                                  .toList(),
                              onChanged: (v) => setLocal(() => line.rawId = v),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: line.qty,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                              ],
                              decoration: InputDecoration(
                                labelText: raw != null
                                    ? 'كمية (${InventoryUom.labelAr(raw.recipeUom)})'
                                    : 'كمية',
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            onPressed: () => setLocal(() {
                              line.qty.dispose();
                              ingredients.removeAt(e.key);
                            }),
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ),
                        ],
                      ),
                    );
                  }),
                  TextButton.icon(
                    onPressed: raws.isEmpty
                        ? null
                        : () => setLocal(() {
                              ingredients.add(_IngDraft(rawId: raws.first.id));
                            }),
                    icon: const Icon(Icons.add),
                    label: const Text('مادة خام'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: yieldCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'إجمالي وزن/كمية العجنة الناتجة (جرام)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  Card(
                    color: const Color(0xFFE8F5E9),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'إجمالي تكلفة العجنة: ${totalCost.toStringAsFixed(3)} د.ك · '
                        'الكمية: ${yieldQty.toStringAsFixed(1)} غ · '
                        'تكلفة الغرام: ${costPerG.toStringAsFixed(6)} د.ك',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const Divider(height: 24),
                  const Text(
                    'المنتجات وكمية العجين لكل وحدة',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  ...allocations.asMap().entries.map((e) {
                    final alloc = e.value;
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              value: alloc.productId,
                              items: products
                                  .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                                  .toList(),
                              decoration: const InputDecoration(
                                labelText: 'منتج',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) => setLocal(() => alloc.productId = v),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: alloc.qty,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'عجين/وحدة (غ)',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          if (costPerG > 0)
                            Padding(
                              padding: const EdgeInsets.only(left: 4, right: 4, top: 12),
                              child: Text(
                                '${(costPerG * (double.tryParse(alloc.qty.text.replaceAll(',', '.')) ?? 0)).toStringAsFixed(3)} د.ك',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                          IconButton(
                            onPressed: () => setLocal(() {
                              alloc.qty.dispose();
                              allocations.removeAt(e.key);
                            }),
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ),
                        ],
                      ),
                    );
                  }),
                  TextButton.icon(
                    onPressed: products.isEmpty
                        ? null
                        : () => setLocal(() {
                              allocations.add(_AllocDraft(productId: products.first.id));
                            }),
                    icon: const Icon(Icons.add),
                    label: const Text('منتج'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            OutlinedButton(
              onPressed: ingredients.isEmpty || yieldQty <= 0
                  ? null
                  : () async {
                      try {
                        final lines = <Map<String, dynamic>>[];
                        for (final line in ingredients) {
                          if (line.rawId == null) continue;
                          final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
                          if (q <= 0) continue;
                          lines.add({'rawMaterialId': line.rawId, 'qty': q});
                        }
                        if (lines.isEmpty) throw Exception('أضف مواد الخام');
                        final next = await ApiService.instance.saveCentralKitchenDoughBatch(
                          restaurantId: restaurantId,
                          id: savedBatchId,
                          name: nameCtrl.text.trim(),
                          totalYieldQty: yieldQty,
                          lines: lines,
                          produceStock: true,
                        );
                        savedBatchId = next.doughBatches.isNotEmpty
                            ? next.doughBatches.first.id
                            : savedBatchId;
                        onState(next);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم تفعيل دفعة العجنة وإضافة رصيد المادة المحضّرة')),
                          );
                        }
                      } catch (error) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$error')));
                        }
                      }
                    },
              child: const Text('تفعيل الدفعة (خصم مخزون)'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              onPressed: ingredients.isEmpty || yieldQty <= 0
                  ? null
                  : () async {
                      try {
                        final lines = <Map<String, dynamic>>[];
                        for (final line in ingredients) {
                          if (line.rawId == null) continue;
                          final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
                          if (q <= 0) continue;
                          lines.add({'rawMaterialId': line.rawId, 'qty': q});
                        }
                        if (lines.isEmpty) throw Exception('أضف مواد الخام');
                        final allocs = <Map<String, dynamic>>[];
                        for (final a in allocations) {
                          if (a.productId == null) continue;
                          final q = double.tryParse(a.qty.text.replaceAll(',', '.')) ?? 0;
                          if (q <= 0) continue;
                          allocs.add({'productId': a.productId, 'qtyPerUnit': q});
                        }
                        var next = await ApiService.instance.saveCentralKitchenDoughBatch(
                          restaurantId: restaurantId,
                          id: savedBatchId,
                          name: nameCtrl.text.trim(),
                          totalYieldQty: yieldQty,
                          lines: lines,
                          allocations: allocs,
                        );
                        savedBatchId = next.doughBatches.isNotEmpty
                            ? next.doughBatches.first.id
                            : savedBatchId;
                        if (allocs.isNotEmpty && savedBatchId != null) {
                          next = await ApiService.instance.applyCentralKitchenDoughBatch(
                            restaurantId: restaurantId,
                            batchId: savedBatchId!,
                            allocations: allocs,
                          );
                        }
                        onState(next);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تم حفظ العجنة وربطها بمكونات المنتجات — استخدم مستشار السعر لاعتماد الأسعار',
                              ),
                            ),
                          );
                        }
                      } catch (error) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('$error')),
                          );
                        }
                      }
                    },
              child: const Text('حفظ وربط بالمنتجات'),
            ),
            if (allocations.length == 1 && allocations.first.productId != null)
              TextButton(
                onPressed: () async {
                  final pid = allocations.first.productId!;
                  final product = products.cast<CentralKitchenProduct?>().firstWhere(
                        (p) => p?.id == pid,
                        orElse: () => null,
                      );
                  if (product == null) return;
                  Navigator.pop(ctx);
                  final fresh = state.products.firstWhere(
                    (p) => p.id == pid,
                    orElse: () => product,
                  );
                  await showCentralKitchenSellingPriceAdvisor(
                    context: context,
                    restaurantId: restaurantId,
                    product: fresh,
                    kitchenState: state,
                    onState: onState,
                  );
                },
                child: const Text('مستشار السعر'),
              ),
          ],
        );
      },
    ),
  );
}
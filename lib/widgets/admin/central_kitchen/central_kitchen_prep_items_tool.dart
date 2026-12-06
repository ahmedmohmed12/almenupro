import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/central_kitchen.dart';
import '../../../services/api_service.dart';
import '../../../utils/inventory_uom.dart';
import '../inventory/inventory_theme.dart';

class _PrepLineDraft {
  _PrepLineDraft({this.rawId}) : qty = TextEditingController(text: '0');
  String? rawId;
  final TextEditingController qty;
}

Future<void> showCentralKitchenPrepItemEditor({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenState state,
  required ValueChanged<CentralKitchenState> onState,
  CentralKitchenPrepItem? existing,
}) async {
  final raws = state.rawMaterials;
  final nameCtrl = TextEditingController(text: existing?.name ?? 'مادة محضّرة');
  final yieldCtrl = TextEditingController(
    text: existing != null ? existing.totalYieldQty.toString() : '1000',
  );
  final ingredients = existing != null && existing.lines.isNotEmpty
      ? existing.lines
          .map((l) => _PrepLineDraft(rawId: l.rawMaterialId)..qty.text = l.qty.toString())
          .toList()
      : <_PrepLineDraft>[_PrepLineDraft(rawId: raws.isNotEmpty ? raws.first.id : null)];

  double previewCost(List<_PrepLineDraft> ings) {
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
        final uom = existing?.recipeUom ?? 'g';
        final perUom = yieldQty > 0 ? totalCost / yieldQty : 0.0;

        return AlertDialog(
          title: Text(existing == null ? 'مادة محضّرة جديدة' : 'تعديل المادة المحضّرة'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: yieldCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'الكمية الناتجة للدفعة (${InventoryUom.labelAr(uom)})',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  if (yieldQty > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'تكلفة الدفعة: ${totalCost.toStringAsFixed(3)} د.ك · '
                        'للوحدة: ${perUom.toStringAsFixed(6)} د.ك/${InventoryUom.labelAr(uom)}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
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
                              decoration: InputDecoration(
                                labelText: raw != null
                                    ? InventoryUom.labelAr(raw.recipeUom)
                                    : 'كمية',
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          IconButton(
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
                              ingredients.add(_PrepLineDraft(rawId: raws.first.id));
                            }),
                    icon: const Icon(Icons.add),
                    label: const Text('مادة خام'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              onPressed: yieldQty <= 0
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
                        final next = await ApiService.instance.saveCentralKitchenPrepItem(
                          restaurantId: restaurantId,
                          id: existing?.id,
                          name: nameCtrl.text.trim(),
                          totalYieldQty: yieldQty,
                          recipeUom: uom,
                          lines: lines,
                        );
                        onState(next);
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (error) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$error')));
                        }
                      }
                    },
              child: const Text('حفظ التركيبة المرجعية'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> showCentralKitchenPrepReproduceDialog({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenState state,
  required CentralKitchenPrepItem prep,
  required ValueChanged<CentralKitchenState> onState,
}) async {
  final raws = state.rawMaterials;
  final batchesCtrl = TextEditingController(text: '1');
  final yieldCtrl = TextEditingController(text: prep.reproduceYieldQty.toString());
  final sourceLines = prep.reproduceLines;
  final ingredients = sourceLines.isNotEmpty
      ? sourceLines
          .map((l) => _PrepLineDraft(rawId: l.rawMaterialId)..qty.text = l.qty.toString())
          .toList()
      : prep.lines
          .map((l) => _PrepLineDraft(rawId: l.rawMaterialId)..qty.text = l.qty.toString())
          .toList();

  if (ingredients.isEmpty && raws.isNotEmpty) {
    ingredients.add(_PrepLineDraft(rawId: raws.first.id));
  }

  double previewCost(List<_PrepLineDraft> ings) {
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
        final batches = double.tryParse(batchesCtrl.text.replaceAll(',', '.')) ?? 1;
        final yieldPerBatch = double.tryParse(yieldCtrl.text.replaceAll(',', '.')) ?? 0;
        final batchCost = previewCost(ingredients) * (batches > 0 ? batches : 1);
        final yieldOut = yieldPerBatch * (batches > 0 ? batches : 1);
        final perUom = yieldPerBatch > 0 ? previewCost(ingredients) / yieldPerBatch : 0.0;

        return AlertDialog(
          title: Text('إعادة تحضير / عجن — ${prep.name}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'مُحمّل من آخر تحضير (يمكن التعديل قبل التنفيذ)',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: batchesCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'عدد الدفعات',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setLocal(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: yieldCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: 'ناتج الدفعة (${InventoryUom.labelAr(prep.recipeUom)})',
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setLocal(() {}),
                        ),
                      ),
                    ],
                  ),
                  if (yieldPerBatch > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'تكلفة التنفيذ: ${batchCost.toStringAsFixed(3)} د.ك · '
                        'ناتج ${yieldOut.toStringAsFixed(1)} ${InventoryUom.labelAr(prep.recipeUom)} · '
                        '${perUom.toStringAsFixed(6)} د.ك/${InventoryUom.labelAr(prep.recipeUom)}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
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
                                labelText: 'مادة خام',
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
                              decoration: InputDecoration(
                                labelText: raw != null
                                    ? InventoryUom.labelAr(raw.recipeUom)
                                    : 'كمية',
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          IconButton(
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
                              ingredients.add(_PrepLineDraft(rawId: raws.first.id));
                            }),
                    icon: const Icon(Icons.add),
                    label: const Text('مادة خام'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              onPressed: yieldPerBatch <= 0 || ingredients.isEmpty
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
                        final next = await ApiService.instance.produceCentralKitchenPrepBatch(
                          restaurantId: restaurantId,
                          prepItemId: prep.id,
                          doughBatchId: prep.doughBatchId,
                          batches: batches > 0 ? batches : 1,
                          totalYieldQty: yieldPerBatch,
                          lines: lines,
                        );
                        onState(next);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم التحضير: خُصم المخزون وأُضيف ${yieldOut.toStringAsFixed(1)} '
                                '${InventoryUom.labelAr(prep.recipeUom)} إلى ${prep.name}',
                              ),
                            ),
                          );
                        }
                      } catch (error) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$error')));
                        }
                      }
                    },
              child: const Text('تنفيذ التحضير'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> showCentralKitchenPrepItemsPanel({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenState state,
  required ValueChanged<CentralKitchenState> onState,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        var localState = state;
        final preps = localState.prepItems;

        Future<void> refresh(CentralKitchenState next) async {
          localState = next;
          onState(next);
          setLocal(() {});
        }

        return AlertDialog(
          title: const Text('المواد المحضّرة'),
          content: SizedBox(
            width: 520,
            height: 420,
            child: preps.isEmpty
                ? const Center(child: Text('لا توجد مواد محضّرة — أنشئ دفعة تحضير أو عجنة'))
                : ListView.builder(
                    itemCount: preps.length,
                    itemBuilder: (_, i) {
                      final p = preps[i];
                      return Card(
                        child: ListTile(
                          title: Text(p.name),
                          subtitle: Text(
                            'رصيد: ${p.currentQty.toStringAsFixed(1)} ${InventoryUom.labelAr(p.recipeUom)} · '
                            'تكلفة: ${p.costPerRecipeUom.toStringAsFixed(6)} د.ك/${InventoryUom.labelAr(p.recipeUom)}',
                          ),
                          isThreeLine: true,
                          trailing: Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'تعديل',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () async {
                                  await showCentralKitchenPrepItemEditor(
                                    context: context,
                                    restaurantId: restaurantId,
                                    state: localState,
                                    onState: (s) => refresh(s),
                                    existing: p,
                                  );
                                },
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: InventoryTheme.accent,
                                  foregroundColor: Colors.black87,
                                ),
                                onPressed: p.reproduceLines.isEmpty && p.doughBatchId == null
                                    ? null
                                    : () async {
                                        await showCentralKitchenPrepReproduceDialog(
                                          context: context,
                                          restaurantId: restaurantId,
                                          state: localState,
                                          prep: p,
                                          onState: (s) => refresh(s),
                                        );
                                      },
                                child: const Text('إعادة تحضير'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
            FilledButton.icon(
              onPressed: () => showCentralKitchenPrepItemEditor(
                context: context,
                restaurantId: restaurantId,
                state: localState,
                onState: (s) => refresh(s),
              ),
              icon: const Icon(Icons.add),
              label: const Text('مادة محضّرة'),
            ),
          ],
        );
      },
    ),
  );
}
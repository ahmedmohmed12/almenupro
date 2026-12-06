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
              child: const Text('حفظ الوصفة'),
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
                                onPressed: p.lines.isEmpty && p.doughBatchId == null
                                    ? null
                                    : () async {
                                        try {
                                          final next =
                                              await ApiService.instance.produceCentralKitchenPrepBatch(
                                            restaurantId: restaurantId,
                                            prepItemId: p.id,
                                            doughBatchId: p.doughBatchId,
                                          );
                                          await refresh(next);
                                          if (ctx.mounted) {
                                            ScaffoldMessenger.of(ctx).showSnackBar(
                                              const SnackBar(content: Text('تم تفعيل دفعة التحضير')),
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
                                child: const Text('تفعيل'),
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